import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/config/icones_lucide.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/member.dart';
import 'package:esystem_church/screens/fidele_shell.dart';
import 'package:esystem_church/screens/home_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/messagerie_lecture_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/carte_membre_visuelle.dart';
import 'package:esystem_church/widgets/en_tete_esc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Refonte complète, lot 1. Design, navigation Menu, en-têtes,
/// boutons. Données EXEMPLE uniquement, jamais réelles.
class _EtatFaux extends AppState {
  _EtatFaux(this._api, {this.eglise, this.utilisateur});

  final ApiService _api;
  final Church? eglise;
  final AppUser? utilisateur;

  @override
  ApiService get api => _api;

  @override
  Church? get church => eglise;

  @override
  AppUser? get user => utilisateur;

  @override
  String get roleLabel => 'Admin d’église';

  @override
  bool get isAdmin => true;

  @override
  bool get canReadFinances => true;

  @override
  bool get canManageFinances => true;

  @override
  bool get canManageMembers => true;
}

const _mere = Church(
  id: 'mere-exemple',
  code: 'ESC-0001',
  name: 'Église Exemple Mère Au Nom Très Long',
  city: 'Abidjan',
  status: 'active',
);

const _annexe = Church(
  id: 'annexe-exemple',
  code: 'ESC-0002',
  name: 'Annexe Exemple',
  parentChurchId: 'mere-exemple',
  city: 'Abidjan',
  status: 'active',
);

Future<FauxApiService> _connecter(WidgetTester tester, String email) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(identifiant: email, password: DemoAccounts.password),
  );
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  return api;
}

Future<void> _pomper(WidgetTester tester, Widget ecran, AppState etat) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: etat),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(theme: AppTheme.theme, home: ecran),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _demonter(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: SizedBox()));
  await tester.pump();
}

Finder _onglet(String libelle) => find.byKey(ValueKey('onglet-$libelle'));

void _sansHamburgerNiFlottant() {
  expect(find.byType(Drawer), findsNothing);
  expect(find.byType(FloatingActionButton), findsNothing);
  expect(
    find.byWidgetPredicate((w) => w is IconeLucide && w.nom == 'menu'),
    findsNothing,
  );
}

void main() {
  setUp(() => MessagerieLectureService.instance.reinitialiserPourTests());

  group('Identité unique', () {
    test('jetons exacts du lot 1', () {
      expect(PaletteEsc.blanc.toARGB32(), 0xFFFFFFFF);
      expect(PaletteEsc.bleu.toARGB32(), 0xFF1877F2);
      expect(PaletteEsc.texte.toARGB32(), 0xFF050505);
      expect(PaletteEsc.texteSecondaire.toARGB32(), 0xFF65676B);
      expect(PaletteEsc.surface.toARGB32(), 0xFFF0F2F5);
      expect(PaletteEsc.boutonSecondaire.toARGB32(), 0xFFE4E6EB);
      expect(PaletteEsc.bordure.toARGB32(), 0xFFCED0D4);
    });

    test('alias historiques sans violet, vert, or ni jaune', () {
      const anciennes = [
        0xFF2A0059,
        0xFF2D0A5E,
        0xFF2E0B54,
        0xFFE8B820,
        0xFFE5A910,
        0xFFF5B81C,
        0xFF15803D,
        0xFF0C5B40,
      ];
      final valeurs = [
        AppTheme.violetProfond,
        AppTheme.or,
        AppTheme.vertFonce,
        PaletteAdmin.violet,
        PaletteAdmin.or,
        PaletteAdmin.vert,
        PaletteAdmin.ambre,
        PaletteMembre.violetRoyal,
        PaletteMembre.or,
      ].map((c) => c.toARGB32());
      for (final ancienne in anciennes) {
        expect(valeurs, isNot(contains(ancienne)));
      }
    });

    test('thèmes global, admin et membre identiques', () {
      for (final theme in [
        AppTheme.theme,
        AppTheme.themeAdmin(AppTheme.theme),
        AppTheme.themeMembre(AppTheme.theme),
      ]) {
        expect(theme.scaffoldBackgroundColor, PaletteEsc.blanc);
        expect(theme.colorScheme.primary, PaletteEsc.bleu);
        expect(theme.colorScheme.onSurface, PaletteEsc.texte);
        expect(theme.appBarTheme.backgroundColor, PaletteEsc.blanc);
        expect(
          theme.filledButtonTheme.style?.backgroundColor?.resolve({}),
          PaletteEsc.bleu,
        );
        expect(
          theme.outlinedButtonTheme.style?.backgroundColor?.resolve({}),
          PaletteEsc.boutonSecondaire,
        );
        expect(theme.inputDecorationTheme.fillColor, PaletteEsc.surface);
        expect(
          theme.floatingActionButtonTheme.backgroundColor,
          PaletteEsc.boutonSecondaire,
        );
        expect(theme.navigationBarTheme.indicatorColor, Colors.transparent);
      }
    });
  });

  group('En-tête et boutons à 390 px', () {
    testWidgets('nom entier, recherche pilule, compteurs', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var messagerie = 0;
      var notifications = 0;
      var recherche = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.theme,
          home: Scaffold(
            body: EnTeteEsc(
              nom: 'Église Exemple Au Nom Très Long Qui Doit Tenir',
              messagesNonLus: 3,
              notificationsNonLues: 2,
              onMessagerie: () => messagerie++,
              onNotifications: () => notifications++,
              onRecherche: () => recherche++,
            ),
          ),
        ),
      );
      expect(
        find.text('Église Exemple Au Nom Très Long Qui Doit Tenir'),
        findsOneWidget,
      );
      expect(find.text('Rechercher'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      await tester.tap(find.byTooltip('Messagerie'));
      await tester.tap(find.byTooltip('Notifications'));
      await tester.tap(find.text('Rechercher'));
      expect(messagerie, 1);
      expect(notifications, 1);
      expect(recherche, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('plus gris, trois points, principal bleu en bas', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.theme,
          home: Scaffold(
            body: Row(
              children: [
                BoutonCreationPlus(onPressed: () {}),
                BoutonPointsSecondaire(onPressed: () {}),
              ],
            ),
            bottomNavigationBar: BoutonPrincipalBas(
              label: 'Terminer',
              onPressed: () {},
            ),
          ),
        ),
      );
      expect(find.byTooltip('Créer'), findsOneWidget);
      expect(find.byIcon(Icons.more_horiz), findsOneWidget);
      final bouton = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(bouton.child, isA<Text>());
      expect(find.text('Terminer'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Coquille mère à 390 px', () {
    testWidgets('cinq onglets, Menu complet, aucun flottant', (tester) async {
      final api = await _connecter(tester, DemoAccounts.adminEmail);
      await _pomper(tester, const HomeScreen(), _EtatFaux(api, eglise: _mere));
      for (final libelle in [
        'Accueil',
        'Membres',
        'Cultes',
        'Finances',
        'Bible',
        'Menu',
      ]) {
        expect(_onglet(libelle), findsOneWidget);
      }
      expect(find.text('Bible'), findsNothing);
      expect(find.text('Services'), findsNothing);
      _sansHamburgerNiFlottant();

      await tester.tap(_onglet('Cultes'));
      await tester.pump(const Duration(milliseconds: 500));
      _sansHamburgerNiFlottant();

      await tester.tap(_onglet('Finances'));
      await tester.pump(const Duration(milliseconds: 500));
      _sansHamburgerNiFlottant();
      expect(find.byTooltip('Enregistrer une contribution'), findsOneWidget);

      await tester.tap(_onglet('Menu'));
      await tester.pump(const Duration(milliseconds: 500));
      _sansHamburgerNiFlottant();
      expect(find.text('Église mère'), findsNothing);
      expect(find.text('Menu'), findsOneWidget);
      expect(find.text('Gouvernance'), findsOneWidget);
      expect(find.text('À traiter'), findsNothing);
      expect(find.text('Messages admin'), findsNothing);
      expect(find.text('Serviteurs'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Assistant'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Assistant'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Mes annexes'),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Mes annexes'), findsOneWidget);
      expect(find.text('Mon église mère'), findsNothing);
      expect(find.text('Paramètres'), findsOneWidget);
      expect(find.text('Mon abonnement'), findsOneWidget);
      expect(find.text('À propos'), findsNothing);
      expect(find.text('Se déconnecter'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      await _demonter(tester);
    });
  });

  group('Coquille annexe à 390 px', () {
    testWidgets('Mes annexes comme mère, mère en lecture seule', (
      tester,
    ) async {
      final api = await _connecter(tester, DemoAccounts.adminEmail);
      await _pomper(
        tester,
        const HomeScreen(),
        _EtatFaux(api, eglise: _annexe),
      );
      await tester.tap(_onglet('Menu'));
      await tester.pump(const Duration(milliseconds: 500));
      _sansHamburgerNiFlottant();
      expect(find.text('Annexe'), findsNothing);
      expect(find.text('Menu'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Mon église mère'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Mon église mère'), findsOneWidget);
      expect(find.text('Lecture seule'), findsOneWidget);
      expect(find.text('Mes annexes'), findsOneWidget);
      expect(find.text('Changer d’église'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      await _demonter(tester);
    });
  });

  group('Coquille fidèle à 390 px', () {
    testWidgets('cinq onglets, Menu, aucun flottant', (tester) async {
      final api = await _connecter(tester, DemoAccounts.membreEmail);
      await _pomper(
        tester,
        const FideleShell(),
        _EtatFaux(
          api,
          eglise: _mere,
          utilisateur: const AppUser(
            id: 'fidele-exemple',
            fullName: 'Awa Koné Exemple',
            email: 'awa@example.ci',
          ),
        ),
      );
      for (final libelle in [
        'Accueil',
        'Bible',
        'Carte',
        'Clavardage',
        'Menu',
      ]) {
        expect(_onglet(libelle), findsOneWidget);
      }
      _sansHamburgerNiFlottant();
      await tester.tap(_onglet('Menu'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      _sansHamburgerNiFlottant();
      expect(find.text('Prendre rendez-vous'), findsNothing);
      expect(find.text('Notes'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Assistant'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Assistant'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Se déconnecter'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Paramètres'), findsOneWidget);
      expect(find.text('À propos'), findsNothing);
      expect(find.text('Se déconnecter'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await _demonter(tester);
    });
  });

  group('Carte fidèle bleu profond', () {
    testWidgets('recto bleu profond, nom entier une ligne', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const membre = Member(
        id: 'membre-exemple',
        matricule: 'GD-001',
        fullName: 'Awa Koné Exemple Au Nom Long',
        status: 'actif',
      );
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: _EtatFaux(FauxApiService(), eglise: _mere),
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: CarteMembreVisuelle(
                  member: membre,
                  qrData: 'GD-001',
                  vertical: true,
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('carte-recto-bleu-profond')), findsOneWidget);
      expect(find.text('Carte de membre'), findsOneWidget);
      expect(find.text('Église Exemple Mère Au Nom Très Long'), findsOneWidget);
      final nom = tester.widget<Text>(
        find.text('Awa Koné Exemple Au Nom Long'),
      );
      expect(nom.maxLines, 1);
      expect(nom.style?.color, PaletteEsc.blanc);
      expect(find.text('GD-001 · Église mère'), findsOneWidget);
      expect(find.text('Code église'), findsOneWidget);
      expect(find.text('ESC-0001'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
