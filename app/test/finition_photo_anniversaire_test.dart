import 'package:esystem_church/models/member.dart';
import 'package:esystem_church/screens/register_fidele_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/app_bottom_bar.dart';
import 'package:esystem_church/widgets/en_tete_esc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _EtatFaux extends AppState {
  _EtatFaux(this._api);
  final ApiService _api;
  @override
  ApiService get api => _api;
}

void main() {
  test('anniversaire sans âge, année masquable', () {
    const visible = Member(id: '1', matricule: 'M-1', fullName: 'Test',
        birthDate: '1990-05-12', status: 'actif');
    const masque = Member(id: '2', matricule: 'M-2', fullName: 'Test',
        birthDate: '1990-05-12', anneeNaissanceVisible: false, status: 'actif');
    expect(visible.anniversaireAffiche, '12 mai 1990');
    expect(masque.anniversaireAffiche, '12 mai');
  });

  testWidgets('inscription naissance et photo facultatives à 390px', (tester) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
      value: _EtatFaux(FauxApiService()),
      child: const MaterialApp(home: RegisterFideleScreen()),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    // Deux étapes, maquette. Étape 1, le code seul.
    expect(find.textContaining('Étape 1 sur 2'), findsOneWidget);
    expect(find.text('Date de naissance, facultatif'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'ESC-F-0001');
    await tester.tap(find.text('Continuer'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Étape 2 sur 2'), findsOneWidget);
    expect(find.text('Date de naissance, facultatif'), findsOneWidget);
    expect(find.text('Photo de profil, facultatif'), findsOneWidget);
    expect(find.textContaining('âge jamais affiché'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('en-tête et pilule fixes pendant défilement à 390px', (tester) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        extendBody: true,
        body: Column(children: [
          EnTeteEsc(nom: 'Membre Test', onRendezVous: () {},
              onNotifications: () {}, onRecherche: () {}),
          Expanded(child: ListView(children: [
            for (var i = 0; i < 40; i++) ListTile(title: Text('Ligne $i')),
          ])),
        ]),
        bottomNavigationBar: BarreDuBas(
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Accueil'),
            NavigationDestination(icon: Icon(Icons.person_outline), label: 'Menu'),
          ],
          selectedIndex: 0,
          onDestinationSelected: (_) {},
          avatarMenu: const AvatarMenuBarre(nom: 'Membre Test'),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    final avant = tester.getTopLeft(find.byTooltip('Rendez-vous'));
    final piluleAvant = tester.getTopLeft(find.byType(BarreDuBas));
    await tester.drag(find.text('Ligne 5'), const Offset(0, -500));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getTopLeft(find.byTooltip('Rendez-vous')), avant);
    expect(tester.getTopLeft(find.byType(BarreDuBas)), piluleAvant);
    expect(find.byTooltip('Notifications'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
