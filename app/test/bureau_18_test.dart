import 'package:esystem_church/bureau/bureau_app.dart';
import 'package:esystem_church/bureau/bureau_modele.dart';
import 'package:esystem_church/bureau/bureau_source.dart';
import 'package:esystem_church/bureau/bureau_synchro.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

/// Bureau 18, copie maquette validée.
/// Inventaire vingt-deux écrans, verrous, boutons,
/// captures 1440 et 1280 écrans principaux.
/// Données fictives tests seulement, heure figée.

class _Source18
    implements
        BureauSource,
        BureauSourceLot2,
        BureauSourceLot3,
        BureauSourceLot5 {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');

  @override
  Future<BureauDonnees> charger(AppState etat) async => BureauDonnees(
    synchroniseLe: DateTime(2026, 12, 19, 6, 5),
    derniereSauvegarde: DateTime(2026, 12, 19, 6, 0),
    membresActifs: 248,
    presencesMois: 186,
    cultesMois: 8,
    recettesMois: 450000,
    depensesMois: 180000,
    compteurs: const {
      BureauModule.membres: 248,
      BureauModule.visiteurs: 6,
      BureauModule.annexes: 3,
      BureauModule.inventaire: 18,
      BureauModule.pastoral: 4,
      BureauModule.enfants: 12,
    },
    lignes: {
      for (final module in BureauModule.values)
        module: [
          BureauLigne(
            'Exemple ${module.libelle}',
            'Détail réel test',
            'Actif',
            'id-${module.name}',
          ),
        ],
      BureauModule.pastoral: const [
        BureauLigne('Marie Exemple', 'Absent · 3 cultes · relance', '', 'm1'),
        BureauLigne(
          'Jean Exemple',
          'malade · priorité haute',
          'en_cours',
          'a1',
        ),
        BureauLigne('Sara Exemple', 'Nouveau · étape accueil', '', 'p1'),
      ],
      BureauModule.budgets: const [
        BureauLigne(
          'Louange',
          'Prévu 100 000 FCFA · réel 80 000 FCFA',
          'Écart 20 000 FCFA',
          'g1',
        ),
        BureauLigne(
          'Accueil',
          'Prévu 50 000 FCFA · réel 60 000 FCFA',
          'Écart -10 000 FCFA · dépassé',
          'g2',
        ),
      ],
      BureauModule.enfants: const [
        BureauLigne(
          'Enfant Exemple',
          'Classe 4-6 · Parent Exemple',
          'Présent',
          'e1',
        ),
        BureauLigne('Classe 4-6', 'Classe · Salle A', '4-6 ans', 'c1'),
      ],
      BureauModule.formation: const [
        BureauLigne(
          'Parcours baptême',
          'Parcours · debutant',
          'Actif',
          'cours1',
        ),
        BureauLigne(
          'Marie Exemple',
          'Présence formation · Parcours baptême',
          'inscrit',
          'i1',
        ),
        BureauLigne(
          'Certificat baptême',
          'Certificat · CERT-1',
          'emis',
          'cert1',
        ),
      ],
      BureauModule.predication: const [
        BureauLigne('Au commencement', 'Genèse 1:1', 'pret', 'pred1'),
      ],
      BureauModule.louange: const [
        BureauLigne(
          'Culte dimanche',
          'Chant exemple | Sol',
          'repetition',
          'lou1',
        ),
      ],
      BureauModule.communication: const [
        BureauLigne('Annonce veillée', 'Texte annonce', 'Annonce', 'ann1'),
        BureauLigne(
          'Campagne Noël',
          'Campagne · cible tous · canal application',
          'programme',
          'camp1',
        ),
      ],
      BureauModule.modeCulte: const [
        BureauLigne(
          'Culte du dimanche',
          'Temple Exemple',
          'dim. 21 déc. 09:00',
          'culte1',
        ),
      ],
    },
    membresLot2: const [
      BureauMembre(
        id: 'm1',
        nom: 'Marie Exemple',
        matricule: 'MEC-001',
        departement: 'Accueil',
        fonction: 'Responsable',
        cellule: 'Cellule Nord',
        statut: 'actif',
      ),
      BureauMembre(
        id: 'm2',
        nom: 'Jean Exemple',
        matricule: 'MEC-002',
        departement: 'Louange',
        cellule: 'Cellule Sud',
        statut: 'actif',
      ),
    ],
    groupes: const [
      BureauGroupe(
        id: 'g1',
        type: BureauGroupeType.departement,
        nom: 'Louange',
        responsableId: 'm2',
        membres: 12,
      ),
      BureauGroupe(
        id: 'g2',
        type: BureauGroupeType.departement,
        nom: 'Accueil',
        responsableId: 'm1',
        membres: 8,
      ),
    ],
    cultesLot2: const [
      BureauCulte(
        id: 'culte1',
        titre: 'Culte du dimanche',
        debut: '2026-12-20T09:00',
        fin: '2026-12-20T11:30',
        lieu: 'Temple Exemple',
        dirigeant: 'Marie Exemple',
        presents: 142,
      ),
    ],
    visiteursLot2: const [
      BureauVisiteur(
        id: 'v1',
        nom: 'Sara Visiteuse',
        venue: '2026-12-13T09:00',
        habitation: 'Bingerville',
        salue: true,
        suivi: 'appel',
        responsableId: 'm1',
        culteId: 'culte1',
      ),
    ],
    finances: const BureauFinances(
      caisse: BureauCaisse(
        entrees: 450000,
        sorties: 180000,
        solde: 270000,
        mouvements: 24,
      ),
    ),
    notifications: const [
      BureauLigne('Visiteurs à rappeler', 'Dimanche', 'En attente'),
    ],
    annexes: const [BureauLigne('Annexe Exemple', 'Abidjan', '42 membres')],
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

  @override
  Future<BureauEtatSynchro> etatSynchro(AppState etat) async =>
      BureauEtatSynchro(
        historique: const [
          BureauHistorique(
            date: '2026-12-19T06:00:00',
            auteur: 'Bureau Exemple',
            action: 'Sauvegarde automatique',
            cible: 'Temple Exemple',
            apres: 'a1b2c3d4e5f6',
          ),
        ],
        sauvegardes: [
          BureauSauvegardeInfo(
            date: DateTime(2026, 12, 19, 6, 0),
            tailleOctets: 48210,
            empreinte: 'a1b2c3d4e5f6',
            automatique: true,
          ),
        ],
        derniereSynchro: DateTime(2026, 12, 19, 6, 5),
      );

  @override
  Future<void> resoudreConflit(
    AppState etat,
    String cleClient, {
    required bool garderLocal,
  }) async {}

  @override
  Future<BureauSauvegardeInfo> sauvegarderLocale(AppState etat) async =>
      BureauSauvegardeInfo(
        date: DateTime(2026, 12, 19, 6, 9),
        tailleOctets: 48210,
        empreinte: 'a1b2c3d4e5f6',
      );

  @override
  Future<void> restaurerLocale(AppState etat) async {}
}

Widget _app(
  BureauModule module, {
  String role = 'admin_eglise',
  bool mere = true,
}) {
  final eglise = Church(
    id: 'eglise-test',
    code: 'ESC-TEST',
    name: 'Église Exemple',
    status: 'active',
    nomTemple: 'Temple Exemple',
    parentChurchId: mere ? null : 'eglise-mere-test',
  );
  final etat = AppState.pourTests(
    api: FauxApiService(),
    user: const AppUser(
      id: 'u1',
      fullName: 'Bureau Exemple',
      email: 'bureau@test.local',
    ),
    church: eglise,
    role: role,
    eglises: [Membership(church: eglise, role: role)],
  );
  return ChangeNotifierProvider<AppState>.value(
    value: etat,
    child: MaterialApp(
      theme: BureauApp.theme,
      home: BureauCoquille(
        source: _Source18(),
        heureFixe: DateTime(2026, 12, 19, 6, 9),
        moduleInitial: module,
      ),
    ),
  );
}

Future<void> _taille(WidgetTester tester, Size taille) async {
  tester.view.physicalSize = taille;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _pomper(WidgetTester tester, BureauModule module) async {
  await tester.pumpWidget(_app(module));
  await tester.runAsync(() async {
    await precacheImage(
      const AssetImage('assets/logo-e-system-pro-transparent.png'),
      tester.element(find.byType(BureauCoquille)),
    );
  });
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pump();
  if (module == BureauModule.projection ||
      module == BureauModule.melangeurDirect) {
    for (var essai = 0; essai < 50; essai++) {
      if (find.text('Genèse 1:1').evaluate().isNotEmpty) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }
  }
}

void main() {
  test('inventaire 18 et navigation 21, Mode Culte bas unique', () {
    expect(inventaire18, hasLength(18));
    expect(navigationBureau, hasLength(21));
    expect(groupesNavigationBureau, [
      'Pilotage',
      'Finances',
      'Gestion',
      'Régie',
      'Système',
    ]);
    expect(navigationBureau.map((m) => m.libelle).toList(), [
      'Tableau de bord',
      'Inventaire',
      'Membres',
      'Visiteurs',
      'Suivi pastoral',
      'Cultes et présences',
      'Annexes',
      'Comptabilité',
      'Budgets départements',
      'Patrimoine',
      'Documents et actes',
      'Communication',
      'Événements et équipes',
      'Formation',
      'Personnel',
      'Projection culte',
      'Mélangeur direct',
      'Prédication',
      'Louange',
      'Rapports dirigeants',
      'Paramètres',
    ]);
    expect(inventaire18.map((f) => f.module).toSet(), hasLength(18));
    expect(inventaire18.where((f) => f.etat == 'Existant'), hasLength(3));
    expect(inventaire18.where((f) => f.etat == 'Partiel'), hasLength(11));
    expect(inventaire18.where((f) => f.etat == 'Nouveau'), hasLength(4));
  });

  test('verrous rôles maquette', () {
    expect(accesModuleBureau('tresorier', BureauModule.budgets), isTrue);
    expect(accesModuleBureau('tresorier', BureauModule.rapports), isTrue);
    expect(accesModuleBureau('tresorier', BureauModule.personnel), isFalse);
    expect(accesModuleBureau('tresorier', BureauModule.parametres), isFalse);
    expect(
      accesModuleBureau('responsable_culte', BureauModule.pastoral),
      isTrue,
    );
    expect(
      accesModuleBureau('responsable_culte', BureauModule.budgets),
      isFalse,
    );
    expect(accesModuleBureau('admin_eglise', BureauModule.personnel), isTrue);
    expect(accesModuleBureau('membre', BureauModule.tableauBord), isFalse);
  });

  for (final module in navigationBureau) {
    testWidgets('écran ${module.libelle} 1440 sans débordement', (
      tester,
    ) async {
      await _taille(tester, const Size(1440, 900));
      await _pomper(tester, module);
      expect(find.text(module.libelle), findsWidgets, reason: module.name);
      expect(tester.takeException(), isNull, reason: module.name);
    });
  }

  testWidgets('boutons inventaire mode culte pastoral budgets', (tester) async {
    await _taille(tester, const Size(1440, 900));
    await _pomper(tester, BureauModule.inventaire);
    expect(find.text('Ouvrir écran'), findsWidgets);
    expect(find.text('Existant'), findsNothing);
    expect(find.text('Partiel'), findsNothing);
    expect(find.widgetWithText(ChoiceChip, 'Nouveau'), findsNothing);
    expect(find.text('Suivi pastoral'), findsWidgets);
    expect(find.text('Budgets départements'), findsWidgets);
    expect(find.text('Formation'), findsWidgets);
    expect(find.text('Enfants'), findsWidgets);

    await tester.tap(find.text('Mode Culte').first);
    await tester.pumpAndSettle();
    for (final etape in const [
      '07:30',
      'Intercession',
      'Accueil QR',
      '08:30',
      '09:15',
      '09:30',
      '10:15',
      'Offrandes',
      '10:30',
      'Appel',
      '11:00',
      'QR Pointer',
      'Générer rapport',
    ]) {
      expect(find.text(etape), findsWidgets, reason: etape);
    }

    await tester.tap(find.text('Suivi pastoral').first);
    await tester.pumpAndSettle();
    for (final action in const [
      'Assigner parrain',
      'Planifier visite',
      'Relance douce',
      'Exporter',
      'Imprimer',
      'Historique audit',
    ]) {
      expect(find.text(action), findsWidgets, reason: action);
    }

    await tester.tap(find.text('Budgets départements').first);
    await tester.pumpAndSettle();
    expect(find.text('Nouvelle enveloppe'), findsOneWidget);
    expect(find.text('Période'), findsOneWidget);
    expect(find.text('Modifier enveloppe'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('boutons enfants formation prédication louange tiroir', (
    tester,
  ) async {
    await _taille(tester, const Size(1440, 900));
    await _pomper(tester, BureauModule.enfants);
    expect(find.text('Nouvel enfant'), findsOneWidget);
    expect(find.text('Remise parent'), findsOneWidget);
    expect(find.text('Alerte sécurité'), findsWidgets);

    await tester.tap(find.text('Formation').first);
    await tester.pumpAndSettle();
    expect(find.text('Nouveau parcours'), findsOneWidget);
    expect(find.text('Certificat'), findsWidgets);

    await tester.tap(find.text('Prédication').first);
    await tester.pumpAndSettle();
    expect(find.text('Genèse 1:1'), findsWidgets);
    expect(find.text('Envoyer projection'), findsOneWidget);
    await tester.tap(find.text('Nouvelle préparation'));
    await tester.pumpAndSettle();
    expect(find.text('Brouillon autosave actif'), findsWidgets);
    await tester.tap(find.text('Retour').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Louange').first);
    await tester.pumpAndSettle();
    expect(find.text('Nouveau programme'), findsOneWidget);
    expect(find.textContaining('Chant exemple'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('verrou personnel trésorier, tutelle même interface', (
    tester,
  ) async {
    await _taille(tester, const Size(1440, 900));
    await tester.pumpWidget(
      _app(BureauModule.personnel, role: 'tresorier', mere: false),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Réservé Pasteur'), findsWidgets);
    expect(find.text('Tutelle'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  const captures = <BureauModule>[
    BureauModule.tableauBord,
    BureauModule.inventaire,
    BureauModule.modeCulte,
    BureauModule.comptabilite,
    BureauModule.budgets,
    BureauModule.personnel,
    BureauModule.enfants,
    BureauModule.formation,
    BureauModule.projection,
    BureauModule.melangeurDirect,
    BureauModule.parametres,
  ];
  for (final largeur in const [1440, 1280]) {
    for (final module in captures) {
      testWidgets('capture bureau 18 ${module.name} $largeur', (tester) async {
        await _taille(
          tester,
          Size(largeur.toDouble(), largeur == 1440 ? 900 : 800),
        );
        await _pomper(tester, module);
        expect(tester.takeException(), isNull, reason: module.name);
        await expectLater(
          find.byType(BureauCoquille),
          matchesGoldenFile('goldens/bureau_18_${module.name}_$largeur.png'),
        );
      });
    }
  }
}
