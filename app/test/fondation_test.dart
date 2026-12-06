import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/fidele.dart';
import 'package:esystem_church/screens/annexes_screen.dart';
import 'package:esystem_church/screens/settings_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/widgets/short_drawer.dart';
import 'faux_api_service.dart';
import 'faux_donnees.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/app_bottom_bar.dart';
import 'package:esystem_church/widgets/common_widgets.dart';
import 'package:esystem_church/widgets/carte_membre_vedette.dart';
import 'package:esystem_church/widgets/screen_header.dart';
import 'package:esystem_church/widgets/soft_button.dart';
import 'package:esystem_church/widgets/soft_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  group('Thème fondation', () {
    test('palette du logo tranchée', () {
      expect(AppTheme.fondPapier, const Color(0xFFF6F2FB));
      expect(AppTheme.bordure, const Color(0xFFDDD3EE));
      expect(AppTheme.violetProfond, const Color(0xFF2A0059));
      expect(AppTheme.violetSecondaire, const Color(0xFF3D0073));
      expect(AppTheme.or, const Color(0xFFE8B820));
      expect(AppTheme.orFonce, const Color(0xFF8A6A12));
      expect(AppTheme.orClair, const Color(0xFFF7ECC8));
      expect(AppTheme.rougeErreur, const Color(0xFFB3261E));
      expect(AppTheme.vertFonce, const Color(0xFF0C5B40));
      expect(AppTheme.bleuFonce, const Color(0xFF1B4F72));
    });

    test('contrastes des textes principaux au moins 4,5:1', () {
      double contraste(Color a, Color b) {
        final l1 = a.computeLuminance();
        final l2 = b.computeLuminance();
        final clair = l1 > l2 ? l1 : l2;
        final sombre = l1 > l2 ? l2 : l1;
        return (clair + 0.05) / (sombre + 0.05);
      }

      const fond = AppTheme.fondPapier;
      expect(contraste(AppTheme.violetProfond, fond), greaterThanOrEqualTo(4.5));
      expect(contraste(AppTheme.orFonce, fond), greaterThanOrEqualTo(4.5));
      expect(contraste(AppTheme.rougeErreur, fond),
          greaterThanOrEqualTo(4.5));
      expect(contraste(AppTheme.vertFonce, fond),
          greaterThanOrEqualTo(4.5));
      expect(contraste(Colors.white, AppTheme.violetProfond),
          greaterThanOrEqualTo(4.5));
      expect(contraste(AppTheme.violetProfond, AppTheme.or),
          greaterThanOrEqualTo(4.5));
      expect(contraste(AppTheme.violetProfond, AppTheme.orClair),
          greaterThanOrEqualTo(4.5));
    });

    test('typographies : Inter, Plus Jakarta Sans, JetBrains Mono', () {
      final textes = AppTheme.theme.textTheme;
      expect(textes.bodyMedium?.fontFamily, contains('Inter'));
      expect(textes.headlineSmall?.fontFamily, contains('Jakarta'));
      expect(textes.titleLarge?.fontFamily, contains('Jakarta'));
      expect(textes.labelSmall?.fontFamily, contains('JetBrainsMono'));
      expect(AppTheme.styleCode.fontFamily, contains('JetBrainsMono'));
    });

    test('typographie : titres 24 gras, sous-titres 18, corps 16, aide 14',
        () {
      final textes = AppTheme.theme.textTheme;
      expect(textes.headlineSmall?.fontSize, 24);
      expect(textes.headlineSmall?.fontWeight, FontWeight.bold);
      expect(textes.titleLarge?.fontSize, 18);
      expect(textes.bodyMedium?.fontSize, 16);
      expect(textes.bodySmall?.fontSize, 14);
    });

    test('champs 56 px, boutons 48 px', () {
      expect(AppTheme.theme.inputDecorationTheme.constraints?.minHeight,
          56);
      final style =
          AppTheme.theme.filledButtonTheme.style;
      expect(
          style?.minimumSize?.resolve({})?.height, 48);
    });
  });

  group('Widgets partagés', () {
    testWidgets('SoftCard affiche son contenu', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: SoftCard(child: Text('Bonjour'))),
      ));
      expect(find.text('Bonjour'), findsOneWidget);
    });

    testWidgets('BoutonAvecAide montre le bouton et son explication',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: BoutonAvecAide(
            label: 'Voir ma carte',
            aide: 'Votre carte, à montrer à l’entrée.',
            onPressed: () {},
          ),
        ),
      ));
      expect(find.text('Voir ma carte'), findsOneWidget);
      expect(find.text('Votre carte, à montrer à l’entrée.'),
          findsOneWidget);
    });

    testWidgets('EnteteEcran montre le titre', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: EnteteEcran(
            titre: 'Accueil',
          ),
        ),
      ));
      expect(find.text('Accueil'), findsOneWidget);
    });

    testWidgets('BarreDuBas : 5 libellés maximum', (tester) async {
      const cinq = [
        NavigationDestination(
            icon: Icon(Icons.home_outlined), label: 'Accueil'),
        NavigationDestination(
            icon: Icon(Icons.account_tree_outlined), label: 'Réseau'),
        NavigationDestination(
            icon: Icon(Icons.people_outlined), label: 'Membres'),
        NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            label: 'Finances'),
        NavigationDestination(
            icon: Icon(Icons.grid_view_outlined), label: 'Modules'),
      ];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          bottomNavigationBar: BarreDuBas(
            destinations: cinq,
            selectedIndex: 0,
            onDestinationSelected: (_) {},
          ),
        ),
      ));
      expect(find.text('Accueil'), findsOneWidget);
      expect(find.text('Modules'), findsOneWidget);
    });

    test('BarreDuBas refuse un 6e libellé', () {
      const six = [
        NavigationDestination(
            icon: Icon(Icons.home_outlined), label: 'Accueil'),
        NavigationDestination(
            icon: Icon(Icons.account_tree_outlined), label: 'Réseau'),
        NavigationDestination(
            icon: Icon(Icons.people_outlined), label: 'Membres'),
        NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            label: 'Finances'),
        NavigationDestination(
            icon: Icon(Icons.campaign_outlined), label: 'Annonces'),
        NavigationDestination(
            icon: Icon(Icons.grid_view_outlined), label: 'Modules'),
      ];
      expect(
        () => BarreDuBas(
          destinations: six,
          selectedIndex: 0,
          onDestinationSelected: (_) {},
        ),
        throwsAssertionError,
      );
    });

    testWidgets('CarteMembreVedette : nom, matricule et église',
        (tester) async {
      const profil = FideleProfil(
        user: AppUser(
            id: 'u1', fullName: 'Marie Kouassi', email: 'm@exemple.ci'),
        church: Church(
            id: 'e1', code: 'ESC-TEST', name: 'Église Test',
            status: 'active'),
        role: 'membre',
        matricule: 'ESC-M-0001',
      );
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: CarteMembreVedette(
              profil: profil, onVoirCarte: () {}),
        ),
      ));
      expect(find.text('Marie Kouassi'), findsOneWidget);
      expect(find.text('ID · ESC-M-0001'), findsOneWidget);
      expect(find.text('Église Test'), findsOneWidget);
      expect(find.text('Code église · ESC-TEST'), findsOneWidget);
      expect(find.text('Église mère'), findsOneWidget);
      expect(find.text('Ma carte'), findsOneWidget);
      expect(find.text('QR'), findsOneWidget);
    });

    testWidgets('StatCard : libellé long sur une ligne, sans coupure',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              // Ratio 1,6 : la carte porte désormais une icône
              // (maquette Charismatic OS), la cellule plate 1,9
              // ne loge plus son contenu.
              childAspectRatio: 1.6,
              children: const [
                StatCard(
                  label: 'Offrandes confirmées',
                  value: '0 FCFA',
                  icon: Icons.trending_up,
                ),
              ],
            ),
          ),
        ),
      ));
      await tester.pump();
      expect(find.text('OFFRANDES CONFIRMÉES'), findsOneWidget);
      expect(find.text('0 FCFA'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Tiroir : les entrées de la maquette, une par fonction',
        (tester) async {
      // Fenêtre haute pour que tout le tiroir soit construit.
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(800, 3000);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>(
          create: (_) => AppState(),
          child: MaterialApp(
            theme: AppTheme.theme,
            home: Scaffold(
              drawer: TiroirCourt(onAller: (_) {}),
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => Scaffold.of(context).openDrawer(),
                  child: const Text('Ouvrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Ouvrir'));
      await tester.pump();
      // Les entrées de la maquette, tiroir latéral (celles sans condition de
      // rôle sont visibles ici). Les 4 fonctionnalités paramètres
      // restantes vivent dans Réglages, onglet Outils (maquette,
      // 6 déc. 2026) : elles ne sont plus dans le tiroir. « Mon
      // abonnement » est revenu dans le tiroir, section Compte
      // (correction web27, point N) : trop caché en 5e onglet de
      // Réglages. « Notifications » a quitté le tiroir (point B) :
      // la cloche de l'en-tête suffit.
      for (final label in [
        'RÉSEAU & PUBLICATIONS',
        'Mes annexes',
        'COMPTE',
        'Réglages',
        'Mon abonnement',
        'À propos de e-System Church',
        'Se déconnecter',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      // Les anciennes entrées ont déménagé dans leur écran parent.
      for (final label in [
        'Paiements automatiques',
        'File hors ligne',
        'Qualité et bascule',
        'Sauvegarde et Drive',
        'Notifications',
        'OUTILS',
        'Cultes et Présences',
        'Prières',
        'Serviteurs',
        'Rapports d’annexe',
        'Modules de l’église',
      ]) {
        expect(find.text(label), findsNothing);
      }
      expect(find.text('Modules'), findsNothing);
    });

    testWidgets(
        'Tiroir : les entrées Réseau & publications ouvrent leur écran',
        (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(800, 3000);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      // Réglages lit les paramètres et les rôles dès l'initState :
      // le faux service doit être connecté, sinon « Non connecté ».
      final api = FauxApiService();
      await tester.runAsync(
        () => api.login(
          identifiant: DemoAccounts.adminEmail,
          password: DemoAccounts.password,
        ),
      );
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          // L’API réelle n’est pas initialisée sur un `AppState()`
          // nu (`_api` late, posé par `init()`) : les écrans ouverts
          // depuis le tiroir lisent `api` dès `initState`.
          value: _EtatFaux(api),
          child: MaterialApp(
            theme: AppTheme.theme,
            home: Scaffold(
              drawer: TiroirCourt(onAller: (_) {}),
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => Scaffold.of(context).openDrawer(),
                  child: const Text('Ouvrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      Future<void> ouvrirDepuisTiroir(
          String libelle, Type typeEcran) async {
        await tester.tap(find.text('Ouvrir'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(libelle));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(typeEcran), findsOneWidget);
        // Retour à l’accueil pour rouvrir le tiroir.
        await tester.pageBack();
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }

      await ouvrirDepuisTiroir('Mes annexes', AnnexesScreen);
      // Les 5 fonctionnalités paramètres ont déménagé dans Réglages,
      // onglet Outils : le tiroir n'ouvre plus que Réglages.
      await ouvrirDepuisTiroir('Réglages', SettingsScreen);
      expect(tester.takeException(), isNull);
    });
  });
}

/// État factice pour les tests de navigation : l’API réelle n’est
/// jamais appelée, les écrans ouverts lisent le faux service.
class _EtatFaux extends AppState {
  _EtatFaux(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;
}

