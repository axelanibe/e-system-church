import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/messagerie.dart';
import 'package:esystem_church/screens/abonnement_screen.dart';
import 'package:esystem_church/screens/activites_screen.dart';
import 'package:esystem_church/screens/diffuser_annonce_dialog.dart';
import 'package:esystem_church/screens/annexes_screen.dart';
import 'package:esystem_church/screens/attestations_screen.dart';
import 'package:esystem_church/screens/cultes_direct_screen.dart';
import 'package:esystem_church/screens/departements_screen.dart';
import 'package:esystem_church/screens/file_hors_ligne_screen.dart';
import 'package:esystem_church/screens/gouvernance_screen.dart';
import 'package:esystem_church/screens/home_screen.dart';
import 'package:esystem_church/screens/identite_institutionnelle_screen.dart';
import 'package:esystem_church/screens/mes_eglises_screen.dart';
import 'package:esystem_church/screens/messagerie_liste_screen.dart';
import 'package:esystem_church/screens/messages_admin_screen.dart';
import 'package:esystem_church/screens/modules_screen.dart';
import 'package:esystem_church/screens/mon_eglise_screen.dart';
import 'package:esystem_church/screens/notifications_screen.dart';
import 'package:esystem_church/screens/paiements_screen.dart';
import 'package:esystem_church/screens/pastoral_screen.dart';
import 'package:esystem_church/screens/patrimoine_screen.dart';
import 'package:esystem_church/screens/prieres_screen.dart';
import 'package:esystem_church/screens/rapports_culte_activite_screen.dart';
import 'package:esystem_church/screens/rapports_mere_screen.dart';
import 'package:esystem_church/screens/annexe_detail_screen.dart';
import 'package:esystem_church/screens/rendez_vous_admin_screen.dart';
import 'package:esystem_church/screens/serviteurs_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/app_bottom_bar.dart';
import 'package:esystem_church/widgets/short_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Correction des 4 écarts restants de web20 (base fb39d6b) :
/// tiroir admin fond blanc, pages secondaires admin sous le thème
/// admin (#2D0A5E, fond #F8F6FC), Services en une colonne sur
/// bureau (point 9, la grille 2 colonnes est retirée), en-tête de
/// la Messagerie membre horizontal. Données EXEMPLE uniquement,
/// jamais réelles.
class _EtatFaux extends AppState {
  _EtatFaux(this._api, {this.admin = true});

  final ApiService _api;
  final bool admin;

  @override
  ApiService get api => _api;

  @override
  bool get canReadFinances => true;

  @override
  bool get canManageFinances => true;

  @override
  bool get isAdmin => admin;

  // Église de démo (faux_api_service) : Mon église lit son code
  // dès l'initState.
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

/// Le thème admin de l'écran poussé : le Scaffold est sous un
/// Theme dont le fond est #F8F6FC et le primaire #2D0A5E, en-tête
/// blanc (maquette Charismatic, S1).
void _expectThemeAdmin(WidgetTester tester) {
  final theme = tester.widget<Theme>(
    find
        .ancestor(of: find.byType(Scaffold).first, matching: find.byType(Theme))
        .first,
  );
  expect(theme.data.scaffoldBackgroundColor, PaletteAdmin.fond);
  expect(theme.data.colorScheme.primary, PaletteAdmin.violet);
  expect(theme.data.appBarTheme.backgroundColor, Colors.white);
}

void main() {
  group('Tiroir admin', () {
    testWidgets('fond blanc sur tout le tiroir', (tester) async {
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
      final tiroir = tester.widget<Drawer>(find.byType(Drawer));
      expect(tiroir.backgroundColor, Colors.white);
      expect(tester.takeException(), isNull);
    });
  });

  group('Pages secondaires admin', () {
    testWidgets('Mes annexes sous le thème admin', (tester) async {
      await _pomper(tester, const AnnexesScreen());
      expect(find.text('Mes annexes'), findsWidgets);
      // Lot Mes annexes rangée (maquette 6 déc. 2026) : une seule
      // carte « Mon réseau », bandeau doré et carte « Annexes »
      // séparée retirés, transfert compact présent.
      expect(find.text('Mon réseau'), findsOneWidget);
      expect(find.text('Transfert inter-annexes'), findsOneWidget);
      expect(find.text('Code de tutelle'), findsOneWidget);
      expect(find.text('Demandes de rattachement'), findsOneWidget);
      expect(find.text('Alertes des annexes'), findsOneWidget);
      // Le + de création est dans l’AppBar, pas un gros bouton.
      expect(find.byTooltip('Créer une nouvelle annexe'), findsOneWidget);
      expect(find.text('Créer une sous-église'), findsNothing);
      expect(
          find.text(
              'Mon église et ses annexes, transferts, rattachements, alertes.'),
          findsNothing);
      expect(find.text('Gérer les annexes'), findsNothing);
      expect(find.text('Transferts de membres'), findsNothing);
      _expectThemeAdmin(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Modale Diffuser une annonce sous le thème admin',
        (tester) async {
      // La modale hérite du thème de l'appelant (tableau de bord
      // sous themeAdmin en production) : l'écran de test
      // l'enveloppe dans le thème admin.
      await _pomper(
        tester,
        Builder(
          builder: (context) => Theme(
            data: AppTheme.themeAdmin(Theme.of(context)),
            child: Scaffold(
              body: FilledButton(
                onPressed: () => diffuserAnnonce(context),
                child: const Text('Ouvrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Ouvrir'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Diffuser une annonce'), findsOneWidget);
      expect(find.text('Annonces récentes'), findsOneWidget);
      _expectThemeAdmin(tester);
      expect(tester.takeException(), isNull);
    });
  });

  group('Pages secondaires admin : audit complet', () {
    // Toutes les pages secondaires admin poussées depuis le tiroir,
    // le tableau de bord ou les Modules, sans exception : chacune
    // s'enveloppe elle-même dans le thème admin.
    final ecrans = <String, Widget>{
      'Mes églises': const MesEglisesScreen(),
      'Notifications': const NotificationsScreen(),
      'Paiements automatiques': const PaiementsScreen(),
      'File hors ligne': const FileHorsLigneScreen(),
      'Mon abonnement': const AbonnementScreen(),
      'Prières': const PrieresScreen(),
      'Mon église': const MonEgliseScreen(),
      'Suivi pastoral': const PastoralScreen(),
      'Rapports de la mère': const RapportsMereScreen(),
      'Détail de l’annexe': const AnnexeDetailScreen(annexeId: 'demo'),
      'Départements': const DepartementsScreen(),
      'Cultes en direct': const CultesDirectScreen(),
      'Activités': const ActivitesScreen(),
      'Serviteurs': const ServiteursScreen(),
      'Gouvernance': const GouvernanceScreen(),
      'Patrimoine': const PatrimoineScreen(),
      'Messages admin': const MessagesAdminScreen(),
      'Rapports de culte': const RapportsCulteActiviteScreen(),
      'Rendez-vous': const RendezVousAdminScreen(),
      'Attestations d’actes': const AttestationsScreen(),
      'Identité institutionnelle': const IdentiteInstitutionnelleScreen(),
    };
    for (final entree in ecrans.entries) {
      testWidgets('${entree.key} sous le thème admin', (tester) async {
        await _pomper(tester, entree.value);
        _expectThemeAdmin(tester);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('Modules', () {
    testWidgets('une seule colonne sur bureau (1920 px)', (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _pomper(tester, const ModulesScreen());
      // Point 9 : plus de grille 2 colonnes, des lignes pleine
      // largeur. Une ligne fait ~696 px (760 bornés, moins marges
      // 16 et padding 14 de la section, moins bordures), contre
      // ~340 px en 2 colonnes.
      expect(find.byType(GridView), findsNothing);
      final ligne = find.ancestor(
        of: find.text('Cultes en direct'),
        matching: find.byType(InkWell),
      );
      expect(tester.getRect(ligne.first).width, greaterThan(650));
      expect(tester.takeException(), isNull);
    });
  });

  group('Messagerie membre', () {
    testWidgets('titre et compteur horizontaux, en ligne', (tester) async {
      await _pomper(
        tester,
        const MessagerieListeScreen(),
        admin: false,
        theme: AppTheme.themeMembre(AppTheme.theme),
      );
      expect(find.text('0 conversations'), findsOneWidget);
      // En colonne verticale, une lettre par ligne, le compteur ne
      // mesure qu'une dizaine de pixels de large. Horizontal, il
      // mesure une centaine de pixels.
      final compteur = tester.getSize(find.text('0 conversations'));
      expect(compteur.width, greaterThan(50));
      for (final e in find.text('Messagerie').evaluate()) {
        final taille = tester.getSize(find.byWidget(e.widget));
        expect(taille.width, greaterThan(50));
      }
      expect(find.text('+ Nouveau'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('pastille or des non lus, thème membre', (tester) async {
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
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(
              value: _EtatFaux(api, admin: false),
            ),
            ChangeNotifierProvider<PreferencesLocales>.value(
              value: PreferencesLocales(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.themeMembre(AppTheme.theme),
            home: const MessagerieListeScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 300));
      // Pastille or du nombre de non lus (modèle CP) : fond or
      // #E5A910, chiffre violet foncé.
      expect(find.text('1'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).color == PaletteAdmin.or,
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Barre du bas mobile admin', () {
    testWidgets('pas d’onglet Messagerie', (tester) async {
      final api = await _connecter(tester);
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
      final onglets = find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byType(Text),
      );
      final libelles =
          onglets.evaluate().map((e) => (e.widget as Text).data).toList();
      expect(libelles, ['Accueil', 'Bible', 'Membres', 'Finances', 'Services']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('barre du bas fixe après défilement du tableau de bord',
        (tester) async {
      final api = await _connecter(tester);
      tester.view.physicalSize = const Size(390, 580);
      tester.view.devicePixelRatio = 1.0;
      // Zone sûre iPhone simulée : 34 px en bas (indicateur d'accueil).
      tester.view.padding = const FakeViewPadding(bottom: 34);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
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
      expect(find.byType(NavigationBar), findsOneWidget);
      // La barre descend jusqu'au bord de l'écran, jamais coupée, et
      // ses libellés restent au-dessus de la zone sûre (34 px). La
      // mesure porte sur BarreDuBas : la NavigationBar est dedans,
      // au-dessus de la marge de zone sûre, son bas est à 546.
      final barre = tester.getRect(find.byType(BarreDuBas));
      expect(barre.bottom, 580);
      final libelles = find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byType(Text),
      );
      for (var i = 0; i < libelles.evaluate().length; i++) {
        expect(
          tester.getRect(libelles.at(i)).bottom,
          lessThanOrEqualTo(580 - 34),
        );
      }
      // L'assistant flottant, placé par le Scaffold au-dessus de la
      // barre, remonte seul avec elle.
      final assistant =
          tester.getRect(find.byType(FloatingActionButton));
      expect(assistant.bottom, lessThanOrEqualTo(barre.top));
      expect(find.byType(FloatingActionButton).hitTestable(),
          findsOneWidget);
      // Le tableau de bord défile sous la barre, qui reste en place.
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -800),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      final barreApres = tester.getRect(find.byType(BarreDuBas));
      expect(barreApres.top, greaterThanOrEqualTo(0));
      expect(barreApres.bottom, 580);
      expect(find.byType(NavigationBar).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
