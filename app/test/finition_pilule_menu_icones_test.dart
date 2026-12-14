import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/widgets/app_bottom_bar.dart';
import 'package:esystem_church/widgets/en_tete_esc.dart';
import 'package:esystem_church/widgets/menu_esc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('pilule verre, menu sans chevron, icônes 44 et 22 à 390px', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    var rdv = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.themePourFacteur(1),
        home: Scaffold(
          extendBody: true,
          body: Stack(
            children: [
              Container(color: const Color(0xFF0B3D91)),
              ListView(
                children: [
                  EnTeteEsc(
                    nom: 'Église de test',
                    onMessagerie: () {},
                    onRendezVous: () => rdv++,
                    rendezVousEnAttente: 3,
                    onNotifications: () {},
                    onRecherche: () {},
                  ),
                  GroupeMenuEsc(
                    titre: 'Menu',
                    limite: null,
                    sousTitres: false,
                    entrees: [
                      EntreeMenuEsc(
                        icone: 'users',
                        titre: 'Membres',
                        compteur: 2,
                        onTap: () {},
                      ),
                      EntreeMenuEsc(
                        icone: 'wallet',
                        titre: 'Finances',
                        onTap: () {},
                      ),
                    ],
                  ),
                  IconButton(
                    tooltip: 'Imprimer',
                    onPressed: () {},
                    icon: const Icon(Icons.print_outlined),
                  ),
                ],
              ),
            ],
          ),
          bottomNavigationBar: BarreDuBas(
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                label: 'Accueil',
              ),
              NavigationDestination(
                icon: Icon(Icons.book_outlined),
                label: 'Bible',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline),
                label: 'Menu',
              ),
            ],
            badges: const [null, 5, null],
            selectedIndex: 0,
            onDestinationSelected: (_) {},
            avatarMenu: const AvatarMenuBarre(nom: 'Axel Test'),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(find.text('Membres'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    // Aucun chevron dans les lignes Menu.
    expect(
      find.byWidgetPredicate((w) => w.toString().contains('chevron-right')),
      findsNothing,
    );
    // Touche icône minimum 44, icône 22 par thème.
    final bouton = tester.getSize(find.byType(IconButton));
    expect(bouton.width, greaterThanOrEqualTo(44));
    expect(bouton.height, greaterThanOrEqualTo(44));
    final icone = tester.widget<Icon>(find.byIcon(Icons.print_outlined));
    expect(icone.size ?? 22, 22);
    // Rendez-vous un toucher.
    await tester.tap(find.byTooltip('Rendez-vous'));
    expect(rdv, 1);
    expect(tester.takeException(), isNull);
  });
}
