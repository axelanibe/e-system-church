import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/fidele.dart';
import 'package:esystem_church/screens/annexes_screen.dart';
import 'package:esystem_church/screens/settings_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/maquette/menu_maquette.dart';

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
    test('palette unique du lot 1', () {
      expect(AppTheme.fondPapier, PaletteEsc.blanc);
      expect(AppTheme.bordure, PaletteEsc.bordure);
      expect(AppTheme.violetProfond, PaletteEsc.texte);
      expect(AppTheme.or, PaletteEsc.bleu);
      expect(AppTheme.orClair, PaletteEsc.surface);
      expect(AppTheme.rougeErreur, PaletteEsc.rouge);
      expect(AppTheme.vertFonce, PaletteEsc.bleu);
      expect(AppTheme.bleuFonce, PaletteEsc.bleu);
    });

    test('contrastes des textes principaux au moins 4,5:1', () {
      double contraste(Color a, Color b) {
        final l1 = a.computeLuminance();
        final l2 = b.computeLuminance();
        final clair = l1 > l2 ? l1 : l2;
        final sombre = l1 > l2 ? l2 : l1;
        return (clair + 0.05) / (sombre + 0.05);
      }

      expect(
        contraste(PaletteEsc.texte, PaletteEsc.blanc),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contraste(PaletteEsc.texteSecondaire, PaletteEsc.blanc),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contraste(PaletteEsc.rouge, PaletteEsc.blanc),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contraste(PaletteEsc.texte, PaletteEsc.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contraste(PaletteEsc.texte, PaletteEsc.boutonSecondaire),
        greaterThanOrEqualTo(4.5),
      );
      // Blanc sur bleu, texte gras du bouton principal, grand texte.
      expect(contraste(Colors.white, PaletteEsc.bleu), greaterThanOrEqualTo(3));
    });

    test('typographies : Inter et JetBrains Mono', () {
      final textes = AppTheme.theme.textTheme;
      expect(textes.bodyMedium?.fontFamily, contains('Inter'));
      expect(textes.headlineSmall?.fontFamily, contains('Inter'));
      expect(textes.titleLarge?.fontFamily, contains('Inter'));
      expect(textes.labelSmall?.fontFamily, contains('JetBrainsMono'));
      expect(AppTheme.styleCode.fontFamily, contains('JetBrainsMono'));
    });

    test('typographie : titres 24 gras, sous-titres 18, corps 16, aide 14', () {
      final textes = AppTheme.theme.textTheme;
      expect(textes.headlineSmall?.fontSize, 24);
      expect(textes.headlineSmall?.fontWeight, FontWeight.bold);
      expect(textes.titleLarge?.fontSize, 18);
      expect(textes.bodyMedium?.fontSize, 16);
      expect(textes.bodySmall?.fontSize, 14);
    });

    test('champs 56 px, boutons 48 px', () {
      expect(AppTheme.theme.inputDecorationTheme.constraints?.minHeight, 56);
      final style = AppTheme.theme.filledButtonTheme.style;
      expect(style?.minimumSize?.resolve({})?.height, 48);
    });
  });

  group('Widgets partagés', () {
    testWidgets('SoftCard affiche son contenu', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: SoftCard(child: Text('Bonjour'))),
        ),
      );
      expect(find.text('Bonjour'), findsOneWidget);
    });

    testWidgets('BoutonAvecAide montre le bouton et son explication', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BoutonAvecAide(
              label: 'Voir ma carte',
              aide: 'Votre carte, à montrer à l’entrée.',
              onPressed: () {},
            ),
          ),
        ),
      );
      expect(find.text('Voir ma carte'), findsOneWidget);
      expect(find.text('Votre carte, à montrer à l’entrée.'), findsOneWidget);
    });

    testWidgets('EnteteEcran montre le titre', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: EnteteEcran(titre: 'Accueil'))),
      );
      expect(find.text('Accueil'), findsOneWidget);
    });

    testWidgets('BarreDuBas : 5 libellés maximum', (tester) async {
      const cinq = [
        NavigationDestination(
          icon: Icon(Icons.home_outlined),
          label: 'Accueil',
        ),
        NavigationDestination(
          icon: Icon(Icons.account_tree_outlined),
          label: 'Réseau',
        ),
        NavigationDestination(
          icon: Icon(Icons.people_outlined),
          label: 'Membres',
        ),
        NavigationDestination(
          icon: Icon(Icons.account_balance_wallet_outlined),
          label: 'Finances',
        ),
        NavigationDestination(
          icon: Icon(Icons.grid_view_outlined),
          label: 'Modules',
        ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: BarreDuBas(
              destinations: cinq,
              selectedIndex: 0,
              onDestinationSelected: (_) {},
            ),
          ),
        ),
      );
      expect(find.text('Accueil'), findsOneWidget);
      // Libellé visible seulement sur l'onglet actif.
      expect(find.text('Modules'), findsNothing);
      expect(find.byKey(const ValueKey('onglet-Modules')), findsOneWidget);
    });

    test('BarreDuBas refuse un 7e libellé', () {
      const sept = [
        NavigationDestination(
          icon: Icon(Icons.home_outlined),
          label: 'Accueil',
        ),
        NavigationDestination(
          icon: Icon(Icons.account_tree_outlined),
          label: 'Réseau',
        ),
        NavigationDestination(
          icon: Icon(Icons.people_outlined),
          label: 'Membres',
        ),
        NavigationDestination(
          icon: Icon(Icons.account_balance_wallet_outlined),
          label: 'Finances',
        ),
        NavigationDestination(
          icon: Icon(Icons.campaign_outlined),
          label: 'Annonces',
        ),
        NavigationDestination(
          icon: Icon(Icons.grid_view_outlined),
          label: 'Modules',
        ),
        NavigationDestination(icon: Icon(Icons.book_outlined), label: 'Bible'),
      ];
      expect(
        () => BarreDuBas(
          destinations: sept,
          selectedIndex: 0,
          onDestinationSelected: (_) {},
        ),
        throwsAssertionError,
      );
    });

    testWidgets('CarteMembreVedette : nom, matricule et église', (
      tester,
    ) async {
      const profil = FideleProfil(
        user: AppUser(
          id: 'u1',
          fullName: 'Marie Kouassi',
          email: 'm@exemple.ci',
        ),
        church: Church(
          id: 'e1',
          code: 'ESC-TEST',
          codeFidele: 'ESC-F-TEST',
          name: 'Église Test',
          status: 'active',
        ),
        role: 'membre',
        matricule: 'ESC-M-0001',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CarteMembreVedette(profil: profil, onVoirCarte: () {}),
          ),
        ),
      );
      expect(find.text('Marie Kouassi'), findsOneWidget);
      expect(find.text('ID · ESC-M-0001'), findsOneWidget);
      expect(find.text('Église Test'), findsOneWidget);
      // Code fidèle affiché, jamais le code de tutelle (E-01).
      expect(find.text('Code fidèle · ESC-F-TEST'), findsOneWidget);
      expect(find.textContaining('ESC-TEST'), findsNothing);
      expect(find.text('Église mère'), findsOneWidget);
      expect(find.text('Membre'), findsWidgets);
      expect(find.text('QR'), findsOneWidget);
    });

    testWidgets('StatCard : libellé long sur une ligne, sans coupure', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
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
        ),
      );
      await tester.pump();
      expect(find.text('OFFRANDES CONFIRMÉES'), findsOneWidget);
      expect(find.text('0 FCFA'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Menu : les entrées regroupées, une par fonction', (
      tester,
    ) async {
      // Fenêtre haute pour que tout le tiroir soit construit.
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(800, 3000);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: _EtatFaux(FauxApiService()),
          child: MaterialApp(
            theme: AppTheme.theme,
            home: const Scaffold(body: MaquetteMenu()),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      // Les entrées du Menu, tiroir latéral (celles sans condition de
      // rôle sont visibles ici). Les 4 fonctionnalités paramètres
      // restantes vivent dans Réglages, onglet Outils (maquette,
      // 6 déc. 2026) : elles ne sont plus dans le tiroir. « Mon
      // abonnement » est revenu dans le tiroir, section Compte
      // (correction web27, point N) : trop caché en 5e onglet de
      // Réglages. « Notifications » a quitté le tiroir (point B) :
      // la cloche de l'en-tête suffit.
      // Lot 1 : groupes Gouvernance, Vie de l’église,
      // Mon espace, Bible dans les onglets.
      expect(find.text('Menu'), findsOneWidget);
      expect(find.text('Mon église'), findsOneWidget);
      expect(find.text('Gouvernance'), findsOneWidget);
      expect(find.text('Bible'), findsNothing);
      expect(find.text('Se déconnecter'), findsNothing);
      for (final label in [
        'Conseil',
        'Mes annexes',
        'Patrimoine',
        'Vie de l’église',
        'Compte',
        'Assistant',
        'Paramètres',
        'Mon abonnement',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      // Les anciennes entrées ont déménagé dans leur écran parent.
      for (final label in [
        'Paiements automatiques',
        'File hors ligne',
        'Qualité et bascule',
        'Sauvegarde et Drive',
        'OUTILS',
        'Cultes et Présences',
        'Rapports d’annexe',
        'Modules de l’église',
        'À propos',
        'À traiter',
        'Messages admin',
        'Serviteurs',
      ]) {
        expect(find.text(label), findsNothing);
      }
      expect(find.text('Modules'), findsNothing);
    });

    testWidgets('Menu : les entrées ouvrent leur écran', (tester) async {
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
            home: const Scaffold(body: MaquetteMenu()),
          ),
        ),
      );
      await tester.pump();

      Future<void> ouvrirDepuisTiroir(String libelle, Type typeEcran) async {
        await tester.tap(find.text(libelle));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(typeEcran), findsOneWidget);
        // Retour à l’accueil pour rouvrir le tiroir.
        await tester.tap(find.text('Retour').last);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }

      await ouvrirDepuisTiroir('Mes annexes', AnnexesScreen);
      // Les 5 fonctionnalités paramètres ont déménagé dans Réglages,
      // onglet Outils : le tiroir n'ouvre plus que Réglages.
      await ouvrirDepuisTiroir('Paramètres', SettingsScreen);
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
