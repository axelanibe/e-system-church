import 'dart:io';
import 'package:esystem_church/bureau/bureau_app.dart';
import 'package:esystem_church/bureau/bureau_modele.dart';
import 'package:esystem_church/bureau/bureau_source.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _SourceTest implements BureauSource {
  @override
  Future<BureauDonnees> charger(AppState etat) async => const BureauDonnees(
    membresActifs: 248,
    presencesMois: 186,
    cultesMois: 8,
    recettesMois: 450000,
    depensesMois: 180000,
    compteurs: {
      BureauModule.membres: 248,
      BureauModule.cultes: 8,
      BureauModule.visiteurs: 6,
      BureauModule.annexes: 3,
    },
    lignes: {
      BureauModule.membres: [
        BureauLigne('Marie Exemple', 'Accueil', 'MEC-001'),
      ],
      BureauModule.cultes: [
        BureauLigne('Culte du dimanche', 'Temple', 'dim. 21 déc. 09:00'),
      ],
      BureauModule.annexes: [
        BureauLigne('Annexe Exemple', 'Abidjan', '42 membres'),
      ],
      BureauModule.communication: [
        BureauLigne('Veillée de prière', 'Vendredi 19:00'),
      ],
      BureauModule.comptabilite: [
        BureauLigne('Recettes du mois', '', '450 000 FCFA'),
        BureauLigne('Dépenses du mois', '', '180 000 FCFA'),
        BureauLigne('Solde du mois', '', '270 000 FCFA'),
      ],
      BureauModule.documents: [
        BureauLigne('Acte de baptême', 'Actes', '2026-014'),
      ],
    },
    notifications: [
      BureauLigne('Visiteurs à rappeler', 'Dimanche', 'En attente'),
    ],
    annexes: [BureauLigne('Annexe Exemple', 'Abidjan', '42 membres')],
  );

  @override
  Future<List<BureauResultat>> rechercher(
    AppState etat,
    String requete,
  ) async => const [
    BureauResultat('Marie Exemple', 'Membre · MEC-001', BureauModule.membres),
  ];

  @override
  Future<int> rejouerFile(AppState etat) async => 0;
}

AppState _etat(String role) {
  const eglise = Church(
    id: 'eglise-test',
    code: 'ESC-TEST',
    name: 'Église Exemple',
    status: 'active',
    nomTemple: 'Temple Exemple',
  );
  return AppState.pourTests(
    api: FauxApiService(),
    user: const AppUser(
      id: 'u1',
      fullName: 'Bureau Exemple',
      email: 'bureau@test.local',
    ),
    church: eglise,
    role: role,
    eglises: const [Membership(church: eglise, role: 'admin_eglise')],
  );
}

Widget _app(String role) {
  return ChangeNotifierProvider<AppState>.value(
    value: _etat(role),
    child: MaterialApp(
      theme: ThemeData(useMaterial3: true, fontFamily: 'Inter'),
      home: BureauCoquille(source: _SourceTest()),
    ),
  );
}

void main() {
  test('rôles bureau, périmètre par rôle', () {
    expect(modulesPourRole('admin_eglise'), hasLength(12));
    expect(modulesPourRole('tresorier'), contains(BureauModule.comptabilite));
    expect(modulesPourRole('tresorier'), isNot(contains(BureauModule.membres)));
    expect(roleBureauAutorise('membre'), isFalse);
    expect(roleBureauAutorise('super_admin'), isFalse);
  });

  test('conflit hors ligne jamais écrasé', () {
    expect(
      deciderSynchro(
        versionBaseLocale: 3,
        versionServeur: 4,
        dejaRecueParServeur: false,
      ),
      DecisionSynchro.conflit,
    );
    expect(
      deciderSynchro(
        versionBaseLocale: 3,
        versionServeur: 3,
        dejaRecueParServeur: false,
      ),
      DecisionSynchro.envoyer,
    );
    expect(
      deciderSynchro(
        versionBaseLocale: 3,
        versionServeur: 9,
        dejaRecueParServeur: true,
      ),
      DecisionSynchro.dejaEnvoyee,
    );
  });

  test('cache bureau, aller retour sans jeton', () {
    const donnees = BureauDonnees(
      membresActifs: 12,
      compteurs: {BureauModule.membres: 12},
      lignes: {
        BureauModule.membres: [BureauLigne('A', 'B', 'C')],
      },
    );
    final relu = BureauDonnees.fromJson(donnees.toJson());
    expect(relu.membresActifs, 12);
    expect(relu.lignes[BureauModule.membres]!.single.titre, 'A');
    expect(donnees.toJson().toString(), isNot(contains('token')));
  });

  testWidgets('bureau 1440, navigation maquette et capture', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app('admin_eglise'));
    await tester.runAsync(() async {
      await precacheImage(
        const AssetImage('assets/logo-e-system-pro-transparent.png'),
        tester.element(find.byType(BureauCoquille)),
      );
    });
    await tester.pumpAndSettle();

    expect(find.text('NAVIGATION'), findsOneWidget);
    expect(find.text('PILOTAGE'), findsOneWidget);
    expect(find.text("VIE DE L'ÉGLISE"), findsOneWidget);
    expect(find.text('ADMINISTRATION'), findsWidgets);
    expect(find.text('Tableau de bord'), findsWidgets);
    expect(find.text('248'), findsWidgets);
    expect(find.text('Rechercher, agir  Ctrl K'), findsOneWidget);
    expect(find.text('450 000 FCFA'), findsOneWidget);
    expect(find.text('180 000 FCFA'), findsOneWidget);
    expect(find.text('270 000 FCFA'), findsOneWidget);
    expect(find.text('dim. 21 déc. 09:00'), findsOneWidget);
    expect(find.text('Synchronisé'), findsOneWidget);
    expect(find.textContaining('Réservé au bureau'), findsNothing);
    expect(find.text('PRÊT'), findsNothing);
    expect(find.text('Lecture du registre'), findsNothing);
    expect(find.text('Bureau Exemple'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Capture comparée à la maquette, régénérée par --update-goldens.
    // Le PNG binaire est livré avec le rapport, hors poussée texte.
    if (File('test/goldens/bureau_lot1_1440.png').existsSync()) {
      await expectLater(
        find.byType(BureauCoquille),
        matchesGoldenFile('goldens/bureau_lot1_1440.png'),
      );
    }

    await tester.tap(find.text('Membres').first);
    await tester.pumpAndSettle();
    expect(find.text('Marie Exemple'), findsOneWidget);
    expect(find.text('Lecture · Lot 2'), findsOneWidget);

    await tester.tap(find.text('Comptabilité').first);
    await tester.pumpAndSettle();
    if (File('test/goldens/bureau_comptabilite_1440.png').existsSync()) {
      await expectLater(
        find.byType(BureauCoquille),
        matchesGoldenFile('goldens/bureau_comptabilite_1440.png'),
      );
    }

    await tester.tap(find.text('Module projection'));
    await tester.pumpAndSettle();
    expect(find.text('Lot 4'), findsOneWidget);
    if (File('test/goldens/bureau_projection_1440.png').existsSync()) {
      await expectLater(
        find.byType(BureauCoquille),
        matchesGoldenFile('goldens/bureau_projection_1440.png'),
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Ctrl K ouvre la recherche globale', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app('admin_eglise'));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.text('Recherche globale'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Marie');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Marie Exemple'), findsOneWidget);
  });

  testWidgets('trésorier ne voit pas les membres', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app('tresorier'));
    await tester.pumpAndSettle();
    expect(find.text('Comptabilité'), findsWidgets);
    expect(find.text('Membres'), findsNothing);
  });
}
