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
  Future<BureauDonnees> charger(AppState etat) async => BureauDonnees(
    synchroniseLe: DateTime(2026, 12, 16, 18, 5),
    membresActifs: 248,
    presencesMois: 186,
    cultesMois: 8,
    recettesMois: 450000,
    depensesMois: 180000,
    compteurs: const {
      BureauModule.membres: 248,
      BureauModule.cultes: 8,
      BureauModule.visiteurs: 6,
      BureauModule.annexes: 3,
    },
    lignes: const {
      BureauModule.membres: [
        BureauLigne('Marie Exemple', 'Accueil', 'MEC-001'),
        BureauLigne('Jean Exemple', 'Louange', 'MEC-002'),
        BureauLigne('Awa Exemple', 'Écodim', 'MEC-003'),
        BureauLigne('Paul Exemple', 'Technique', 'MEC-004'),
        BureauLigne('Ruth Exemple', 'Intercession', 'MEC-005'),
      ],
      BureauModule.cultes: [
        BureauLigne('Culte du dimanche', 'Temple', 'dim. 21 déc. 09:00'),
        BureauLigne('Culte du soir', 'Temple', 'dim. 21 déc. 17:00'),
        BureauLigne('Étude biblique', 'Salle annexe', 'mer. 24 déc. 18:30'),
        BureauLigne('Veillée', 'Temple', 'ven. 26 déc. 21:00'),
      ],
      BureauModule.evenements: [
        BureauLigne('Répétition louange', 'Temple', 'sam. 20 déc. 15:00'),
        BureauLigne('Réunion bureau', 'Bureau', 'lun. 22 déc. 10:00'),
      ],
      BureauModule.annexes: [
        BureauLigne('Annexe Exemple', 'Abidjan', '42 membres'),
        BureauLigne('Annexe Nord', 'Bouaké', '28 membres'),
        BureauLigne('Annexe Sud', 'San Pedro', '19 membres'),
      ],
      BureauModule.communication: [
        BureauLigne('Veillée de prière', 'Temple', 'ven. 19:00'),
        BureauLigne('Camp jeunesse', 'Temple', 'sam. 08:00'),
      ],
      BureauModule.comptabilite: [
        BureauLigne('Recettes du mois', '', '450 000 FCFA'),
        BureauLigne('Dépenses du mois', '', '180 000 FCFA'),
        BureauLigne('Solde du mois', '', '270 000 FCFA'),
      ],
      BureauModule.documents: [
        BureauLigne('Acte de baptême', 'Actes', '2026-014'),
        BureauLigne('Attestation membre', 'Attestations', '2026-015'),
        BureauLigne('Procès verbal bureau', 'Bureau', '2026-016'),
        BureauLigne('Acte de mariage', 'Actes', '2026-017'),
      ],
    },
    notifications: const [
      BureauLigne('Visiteurs à rappeler', 'Dimanche', 'En attente'),
      BureauLigne('Cotisations en retard', 'Décembre', '12 membres'),
      BureauLigne('Rapport mensuel', 'Trésorerie', 'À valider'),
      BureauLigne('Présences dimanche', 'Culte du matin', 'À saisir'),
      BureauLigne('Document à classer', 'Actes', 'En attente'),
      BureauLigne('Annonce veillée', 'Communication', 'À valider'),
    ],
    annexes: const [
      BureauLigne('Annexe Exemple', 'Abidjan', '42 membres'),
      BureauLigne('Annexe Nord', 'Bouaké', '28 membres'),
      BureauLigne('Annexe Sud', 'San Pedro', '19 membres'),
    ],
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

AppState _etat(String role, {bool mere = true}) {
  final eglise = Church(
    id: 'eglise-test',
    code: 'ESC-TEST',
    name: 'Église Exemple',
    status: 'active',
    nomTemple: 'Temple Exemple',
    parentChurchId: mere ? null : 'eglise-mere-test',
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
    eglises: [Membership(church: eglise, role: 'admin_eglise')],
  );
}

Widget _app(String role, {bool mere = true}) {
  return ChangeNotifierProvider<AppState>.value(
    value: _etat(role, mere: mere),
    child: MaterialApp(
      theme: BureauApp.theme,
      home: BureauCoquille(
        source: _SourceTest(),
        heureFixe: DateTime(2026, 12, 16, 18, 9),
      ),
    ),
  );
}

void main() {
  test('rôles bureau, périmètre par rôle', () {
    expect(modulesPourRole('admin_eglise'), hasLength(21));
    expect(modulesPourRole('tresorier'), contains(BureauModule.comptabilite));
    expect(modulesPourRole('tresorier'), hasLength(21));
    expect(accesModuleBureau('tresorier', BureauModule.budgets), isTrue);
    expect(accesModuleBureau('tresorier', BureauModule.personnel), isFalse);
    expect(
      accesModuleBureau('responsable_culte', BureauModule.rapports),
      isFalse,
    );
    expect(roleBureauAutorise('membre'), isFalse);
    expect(roleBureauAutorise('super_admin'), isTrue);
    expect(modulesPourRole('super_admin'), hasLength(21));
    expect(
      modulesPourRole('admin_eglise', estTutelle: true),
      isNot(contains(BureauModule.annexes)),
    );
    expect(modulesPourRole('admin_eglise', estTutelle: true), hasLength(20));
    expect(
      accesModuleBureau('admin_eglise', BureauModule.annexes, estTutelle: true),
      isFalse,
    );
    expect(accesModuleBureau('admin_eglise', BureauModule.annexes), isTrue);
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

    expect(find.text('NAVIGATION'), findsNothing);
    expect(find.text('Administration'), findsNothing);
    expect(find.text('Projection'), findsNothing);
    expect(find.text('Mode Culte'), findsOneWidget);
    expect(find.text('Nouveau'), findsWidgets);
    expect(find.text('En ligne'), findsWidgets);
    expect(find.text('Logiciel bureau'), findsOneWidget);
    expect(find.text('Inventaire'), findsWidgets);
    expect(find.text('Dimanche prêt'), findsNothing);
    expect(find.text('Couverture 18'), findsNothing);
    expect(find.text('Comptabilité · mois en cours'), findsOneWidget);
    expect(find.text('PILOTAGE'), findsOneWidget);
    expect(find.text('Cultes et présences'), findsOneWidget);
    expect(find.text('Événements et équipes'), findsOneWidget);
    expect(find.text('Paramètres'), findsOneWidget);
    expect(find.text('Replier'), findsOneWidget);
    expect(find.text('Tableau de bord'), findsWidgets);
    expect(find.text('248'), findsWidgets);
    expect(find.text('Ctrl K'), findsOneWidget);
    expect(find.textContaining('Synchro'), findsWidgets);
    expect(find.textContaining('Conflits'), findsWidgets);
    expect(find.textContaining('Vue : Église mère'), findsOneWidget);
    expect(find.text('450 000 FCFA'), findsWidgets);
    expect(find.text('180 000 FCFA'), findsOneWidget);
    expect(find.text('270 000 FCFA'), findsWidgets);
    expect(find.text('dim. 21 déc. 09:00'), findsNothing);
    // Aucun doublon centre et rail. Rail seul domicile À traiter.
    // Centre À valider, activité réelle distincte seulement.
    expect(find.text('À valider'), findsWidgets);
    expect(find.text('À traiter'), findsWidgets);
    for (final sujet in const [
      'Visiteurs à rappeler',
      'Cotisations en retard',
      'Rapport mensuel',
      'Présences dimanche',
      'Document à classer',
      'Annonce veillée',
    ]) {
      expect(find.text(sujet), findsOneWidget, reason: sujet);
    }
    expect(
      find.textContaining('Aucune validation distincte en attente'),
      findsOneWidget,
    );
    expect(find.text('Acte de baptême'), findsOneWidget);
    expect(find.text('Veillée de prière'), findsOneWidget);
    expect(find.textContaining('Synchro 18:05'), findsOneWidget);
    expect(find.textContaining('Réservé au bureau'), findsNothing);
    expect(find.text('PRÊT'), findsNothing);
    expect(find.text('Lecture du registre'), findsNothing);
    expect(find.text('Bureau Exemple'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Golden bureau inconditionnel, échec si absent ou écart.
    // Régénération volontaire par --update-goldens seulement.
    await expectLater(
      find.byType(BureauCoquille),
      matchesGoldenFile('goldens/bureau_lot1_1440.png'),
    );

    await tester.tap(find.text('Membres').first);
    await tester.pumpAndSettle();
    expect(find.text('Marie Exemple'), findsOneWidget);
    expect(find.text('Gestion'), findsWidgets);
    await expectLater(
      find.byType(BureauCoquille),
      matchesGoldenFile('goldens/bureau_membres_1440.png'),
    );

    await tester.tap(find.text('Comptabilité').first);
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(BureauCoquille),
      matchesGoldenFile('goldens/bureau_comptabilite_1440.png'),
    );

    await tester.tap(find.byKey(const ValueKey('mode-culte-bas')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.widgetWithText(OutlinedButton, 'Projection'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('PROGRAMME DU CULTE'), findsOneWidget);
    expect(find.text('Direct télévision'), findsOneWidget);
    await expectLater(
      find.byType(BureauCoquille),
      matchesGoldenFile('goldens/bureau_projection_1440.png'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('bureau 1280 x 800, tableau de bord dense', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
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
    expect(find.text('Tableau de bord'), findsWidgets);
    expect(find.text('270 000 FCFA'), findsWidgets);
    expect(find.text('Visiteurs à rappeler'), findsOneWidget);
    expect(find.text('Rapport mensuel'), findsOneWidget);
    expect(find.text('Acte de baptême'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(BureauCoquille),
      matchesGoldenFile('goldens/bureau_lot1_1280.png'),
    );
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

  testWidgets('trésorier navigation 22 verrous maquette', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app('tresorier'));
    await tester.pumpAndSettle();
    expect(find.text('Comptabilité'), findsWidgets);
    expect(find.text('Membres'), findsWidgets);
    expect(find.text('Budgets départements'), findsWidgets);
    await tester.tap(find.text('Personnel').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Réservé Pasteur'), findsWidgets);
  });

  testWidgets('tutelle, mêmes interfaces et paramètres que la mère', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app('admin_eglise', mere: false));
    await tester.pumpAndSettle();
    // Même tableau de bord, même navigation, périmètre annexe seul.
    expect(find.text('Tableau de bord'), findsWidgets);
    expect(find.textContaining('Vue : Annexe'), findsOneWidget);
    expect(find.text('Membres'), findsWidgets);
    expect(find.text('Comptabilité'), findsWidgets);
    expect(find.text('Paramètres'), findsWidgets);
    await tester.tap(find.text('Paramètres').last);
    await tester.pumpAndSettle();
    expect(find.text('Annexe sous tutelle'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(BureauCoquille),
      matchesGoldenFile('goldens/bureau_tutelle_1440.png'),
    );
  });
}
