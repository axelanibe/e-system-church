import 'dart:io';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/widgets/coquille_web_ordinateur.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _chargerPolices() async {
  for (final famille in ['Inter', 'PlusJakartaSans', 'Roboto', 'Georgia']) {
    final chargeur = FontLoader(famille);
    for (final fichier in [
      'Inter-Regular.ttf',
      'Inter-Medium.ttf',
      'Inter-SemiBold.ttf',
      'Inter-Bold.ttf',
    ]) {
      final octets = await File('assets/fonts/$fichier').readAsBytes();
      chargeur.addFont(Future.value(ByteData.sublistView(octets)));
    }
    await chargeur.load();
  }
}

Future<void> _pomper(
  WidgetTester tester, {
  required double largeur,
  required double hauteur,
  required List<int> destinations,
  required List<String> actions,
}) async {
  tester.view.physicalSize = Size(largeur, hauteur);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.theme,
      home: Scaffold(
        backgroundColor: const Color(0xFFF0F2F5),
        body: CoquilleWebOrdinateur(
          disposition: dispositionWeb(largeur),
          nomOrganisation: 'Cellule Béthel',
          typeOrganisation: 'Cellule',
          nomMembre: 'Axel Maurice',
          destinations: const [
            DestinationWeb(index: 0, icone: 'home', libelle: 'Réunion'),
            DestinationWeb(index: 1, icone: 'users', libelle: 'Membres'),
            DestinationWeb(index: 2, icone: 'calendar', libelle: 'Présences'),
            DestinationWeb(index: 3, icone: 'wallet', libelle: 'Finances'),
            DestinationWeb(index: 4, icone: 'book-open', libelle: 'Bible'),
            DestinationWeb(
              index: 5,
              icone: 'layout-dashboard',
              libelle: 'Menu',
            ),
          ],
          indexActif: 0,
          onDestination: destinations.add,
          actions: [
            ActionRailWeb(
              icone: 'scan-line',
              libelle: 'Présence',
              detail: 'Prochaine réunion',
              principale: true,
              onTap: () => actions.add('Présence'),
            ),
            ActionRailWeb(
              icone: 'heart-handshake',
              libelle: 'Prière',
              onTap: () => actions.add('Prière'),
            ),
            ActionRailWeb(
              icone: 'wallet',
              libelle: 'Stockage',
              detail: 'Cellule gratuite, packs séparés',
              onTap: () => actions.add('Stockage'),
            ),
            const ActionRailWeb(
              icone: 'scroll-text',
              libelle: 'Bureau et accès',
              onTap: null,
              raisonDesactivee: 'Accès réservé au président.',
            ),
          ],
          notifications: 3,
          onChanger: () => actions.add('Changer'),
          onNotifications: () => actions.add('Notifications'),
          onQr: () => actions.add('Carte QR'),
          centre: ListView(
            padding: const EdgeInsets.all(18),
            children: const [
              Text(
                'Prochaine réunion',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
              ),
              SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: EdgeInsets.all(18),
                  child: Text('Jeudi, prière et enseignement'),
                ),
              ),
              Card(
                child: Padding(
                  padding: EdgeInsets.all(18),
                  child: Text('Membres et présences'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.runAsync(() async {
    await precacheImage(
      const AssetImage('assets/logo-e-system-pro-transparent.png'),
      tester.element(find.byType(MaterialApp)),
    );
  });
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  setUpAll(_chargerPolices);

  test('seuils et mesures validés', () {
    expect(dispositionWeb(1440), DispositionWeb.ordinateur);
    expect(dispositionWeb(1280), DispositionWeb.ordinateur);
    expect(dispositionWeb(1279), DispositionWeb.petitOrdinateur);
    expect(dispositionWeb(1024), DispositionWeb.petitOrdinateur);
    expect(dispositionWeb(834), DispositionWeb.tablette);
    expect(dispositionWeb(390), DispositionWeb.telephone);
    expect(DispositionWeb.ordinateur.navigation, 248);
    expect(DispositionWeb.ordinateur.rail, 320);
    expect(DispositionWeb.petitOrdinateur.navigation, 216);
    expect(DispositionWeb.petitOrdinateur.rail, 280);
    expect(DispositionWeb.tablette.navigation, 84);
  });

  for (final (largeur, hauteur, nom) in [
    (1440.0, 900.0, '1440'),
    (1280.0, 800.0, '1280'),
    (834.0, 1112.0, '834'),
    (390.0, 844.0, '390'),
  ]) {
    testWidgets('coquille $nom, boutons réels, capture', (tester) async {
      final destinations = <int>[];
      final actions = <String>[];
      await _pomper(
        tester,
        largeur: largeur,
        hauteur: hauteur,
        destinations: destinations,
        actions: actions,
      );

      expect(find.text('Prochaine réunion'), findsWidgets);
      expect(find.textContaining('Hors ligne'), findsNothing);
      expect(tester.takeException(), isNull);

      if (largeur >= 1024) {
        expect(find.byKey(const Key('nav-web-ordinateur')), findsOneWidget);
        expect(find.byKey(const Key('rail-web-ordinateur')), findsOneWidget);
        expect(find.text('Priorités'), findsOneWidget);
        expect(find.text('Changer'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('destination-web-Membres')));
        await tester.tap(find.byKey(const ValueKey('action-rail-Présence')));
        await tester.tap(
          find.byKey(const ValueKey('changer-organisation-web')),
        );
        await tester.tap(
          find.byKey(const ValueKey('action-membre-Notifications')),
        );
        await tester.tap(find.byKey(const ValueKey('action-membre-Carte QR')));
        expect(destinations, [1]);
        expect(actions, ['Présence', 'Changer', 'Notifications', 'Carte QR']);
      } else if (largeur >= 700) {
        expect(find.byKey(const Key('nav-tablette-84')), findsOneWidget);
        expect(
          find.byKey(const Key('actions-tablette-deux-colonnes')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('rail-web-ordinateur')), findsNothing);
        await tester.tap(find.byKey(const ValueKey('destination-web-Membres')));
        await tester.tap(find.byKey(const ValueKey('action-rail-Prière')));
        expect(destinations, [1]);
        expect(actions, ['Prière']);
      } else {
        expect(find.byKey(const Key('coquille-web-ordinateur')), findsNothing);
        expect(find.byKey(const Key('nav-web-ordinateur')), findsNothing);
        expect(find.byKey(const Key('rail-web-ordinateur')), findsNothing);
      }

      // Captures locales relues. Binaires non poussables par connecteur.
      final golden = 'goldens/web_ordinateur_base_$nom.png';
      if (File('test/$golden').existsSync()) {
        await expectLater(find.byType(MaterialApp), matchesGoldenFile(golden));
      }
    });
  }
}
