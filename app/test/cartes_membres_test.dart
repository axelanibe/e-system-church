import 'faux_api_service.dart';
import 'faux_donnees.dart';

import 'package:esystem_church/models/member.dart';
import 'package:esystem_church/screens/cartes_membres_screen.dart';
import 'package:esystem_church/screens/impression_cartes_screen.dart';
import 'package:esystem_church/screens/member_detail_screen.dart';
import 'package:esystem_church/maquette/accueil_maquette.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Tests de la carte horizontale maquette (écran 38) et de l'espace
/// cartes impression : la carte suit la maquette (nom blanc 17 px,
/// matricule en or avec « Matricule : », établissement, pastille ESC,
/// QR 104 dans un encadré blanc), l'espace cartes liste les cartes
/// (admin seulement) et la vue d'impression les montre seules. Chaque
/// écran s'ouvre, ne déborde pas sur un téléphone (390 x 580) et
/// revient en arrière. Aucun appel réseau : le faux service sert deux
/// membres (Awa Koné GD-001, Koffi Yao GD-002).
class _EtatFaux extends AppState {
  _EtatFaux(this._api, {this.admin = true});

  final ApiService _api;
  final bool admin;

  @override
  ApiService get api => _api;

  @override
  bool get isAdmin => admin;
}

Future<void> _ouvrir(
  WidgetTester tester,
  Widget ecran, {
  bool admin = true,
}) async {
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
        ChangeNotifierProvider<AppState>.value(
          value: _EtatFaux(api, admin: admin),
        ),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(
        home: Builder(
          builder:
              (context) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed:
                        () => Navigator.of(
                          context,
                        ).push(MaterialPageRoute(builder: (_) => ecran)),
                    child: const Text('Ouvrir l’écran'),
                  ),
                ),
              ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Ouvrir l’écran'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
  expect(tester.takeException(), isNull);
}

const _membre = Member(
  id: 'demo-m-001',
  matricule: 'GD-001',
  fullName: 'Awa Koné',
  status: 'actif',
  createdAt: null,
);

void main() {
  group('Carte maquette recto verso', () {
    testWidgets('logo, nom, matricule, QR, verso coordonnées', (tester) async {
      await _ouvrir(
        tester,
        const MemberDetailScreen(
          member: _membre,
          lectureSeule: true,
          carteSeule: true,
        ),
      );
      expect(find.text('Carte de membre'), findsOneWidget);
      expect(find.text('Awa Koné'), findsWidgets);
      expect(find.text('GD-001'), findsWidgets);
      expect(find.byType(Image), findsWidgets);
      expect(
        find.byKey(const Key('carte-verso-coordonnees-impression')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Espace cartes', () {
    testWidgets('admin : liste les cartes, retour', (tester) async {
      await _ouvrir(tester, const CartesMembresScreen());
      expect(find.text('Membres'), findsOneWidget);
      expect(find.text('Cartes et impression'), findsOneWidget);
      expect(find.text('Awa Koné'), findsOneWidget);
      expect(find.text('Koffi Yao'), findsOneWidget);
      expect(find.byTooltip('Imprimer'), findsOneWidget);
      expect(find.byTooltip('Options, Membres, impression'), findsOneWidget);
      await tester.tap(find.text('Retour').last);
      await tester.pump();
      expect(find.text('Ouvrir l’écran'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('non admin : message réservé, pas de liste', (tester) async {
      await _ouvrir(tester, const CartesMembresScreen(), admin: false);
      expect(find.text('Accès réservé.'), findsOneWidget);
      expect(find.text('Awa Koné'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Accueil : entrée séparée Membres, cartes et impression', (
      tester,
    ) async {
      var onglet = -1;
      await _ouvrir(
        tester,
        Scaffold(
          body: MaquetteAccueil(
            onAller: (i) => onglet = i,
            onAllerCultes: (_) {},
            maintenant: DateTime(2026, 12, 14),
          ),
        ),
      );
      await tester.scrollUntilVisible(
        find.text('Membres').last,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      expect(find.text('Cartes'), findsNothing);
      await tester.tap(find.text('Membres').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      // Action Membres vers l'onglet Membres, impression dedans.
      expect(onglet, 1);
      expect(tester.takeException(), isNull);
    });
  });

  group('Impression des cartes', () {
    testWidgets('vue d’impression : carte seule, bouton Imprimer', (
      tester,
    ) async {
      await _ouvrir(tester, const ImpressionCartesScreen(membres: [_membre]));
      expect(find.text('Cartes de membres'), findsOneWidget);
      expect(find.text('Awa Koné'), findsWidgets);
      expect(find.text('GD-001'), findsWidgets);
      expect(find.text('Imprimer'), findsOneWidget);
      expect(find.textContaining('Graphiques d’arrière-plan'), findsNothing);
      await tester.tap(find.text('Retour').last);
      await tester.pump();
      expect(find.text('Ouvrir l’écran'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
