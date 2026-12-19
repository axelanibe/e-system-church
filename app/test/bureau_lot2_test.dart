import 'dart:convert';

import 'package:esystem_church/bureau/bureau_app.dart';
import 'package:esystem_church/bureau/bureau_modele.dart';
import 'package:esystem_church/bureau/bureau_pdf.dart';
import 'package:esystem_church/bureau/bureau_source.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

const _membres = [
  BureauMembre(
    id: 'm1',
    nom: 'Marie Exemple',
    matricule: 'MEC-001',
    departement: 'Accueil',
    fonction: 'Responsable',
    cellule: 'Cellule Nord',
    statut: 'actif',
    telephone: '0700000001',
  ),
  BureauMembre(
    id: 'm2',
    nom: 'Jean Exemple',
    matricule: 'MEC-002',
    departement: 'Louange',
    fonction: 'Chantre',
    cellule: 'Cellule Nord',
    statut: 'actif',
    telephone: '0700000002',
  ),
  BureauMembre(
    id: 'm3',
    nom: 'Awa Exemple',
    matricule: 'MEC-003',
    departement: 'Écodim',
    fonction: 'Monitrice',
    cellule: 'Cellule Sud',
    statut: 'nouveau_converti',
    telephone: '0700000003',
  ),
  BureauMembre(
    id: 'm4',
    nom: 'Paul Exemple',
    matricule: 'MEC-004',
    departement: 'Technique',
    fonction: 'Régie',
    cellule: 'Cellule Sud',
    statut: 'actif',
    telephone: '0700000004',
  ),
  BureauMembre(
    id: 'm5',
    nom: 'Ruth Exemple',
    matricule: 'MEC-005',
    departement: 'Intercession',
    fonction: 'Responsable',
    cellule: 'Cellule Est',
    statut: 'actif',
    telephone: '0700000005',
  ),
  BureauMembre(
    id: 'm6',
    nom: 'Luc Exemple',
    matricule: 'MEC-006',
    departement: 'Accueil',
    fonction: 'Protocole',
    cellule: 'Cellule Est',
    statut: 'inactif',
    telephone: '0700000006',
  ),
];

class _SourceLot2 implements BureauSource, BureauSourceLot2 {
  final List<String> actions = [];

  @override
  Future<BureauDonnees> charger(AppState etat) async => BureauDonnees(
    synchroniseLe: DateTime(2026, 12, 16, 18, 5),
    membresActifs: 5,
    presencesMois: 186,
    cultesMois: 8,
    recettesMois: 450000,
    depensesMois: 180000,
    compteurs: const {
      BureauModule.membres: 6,
      BureauModule.cultes: 3,
      BureauModule.visiteurs: 2,
      BureauModule.departements: 5,
    },
    membresLot2: _membres,
    groupes: const [
      BureauGroupe(
        id: 'g1',
        type: BureauGroupeType.departement,
        nom: 'Accueil',
        responsableId: 'm1',
        membres: 2,
      ),
      BureauGroupe(
        id: 'g2',
        type: BureauGroupeType.departement,
        nom: 'Louange',
        responsableId: 'm2',
        membres: 1,
      ),
      BureauGroupe(
        id: 'g3',
        type: BureauGroupeType.famille,
        nom: 'Famille Exemple',
        detail: 'Bingerville',
        responsableId: 'm1',
      ),
      BureauGroupe(
        id: 'g4',
        type: BureauGroupeType.cellule,
        nom: 'Cellule Nord',
        detail: 'Nord · mercredi 18:30',
        responsableId: 'm5',
        membres: 2,
      ),
      BureauGroupe(
        id: 'g5',
        type: BureauGroupeType.cellule,
        nom: 'Cellule Sud',
        detail: 'Sud · vendredi 19:00',
        membres: 2,
      ),
    ],
    affectations: const [
      BureauAffectation(
        id: 'a1',
        type: BureauGroupeType.departement,
        membreId: 'm1',
        groupeId: 'g1',
      ),
      BureauAffectation(
        id: 'a2',
        type: BureauGroupeType.cellule,
        membreId: 'm1',
        groupeId: 'g4',
      ),
    ],
    cultesLot2: const [
      BureauCulte(
        id: 'c1',
        titre: 'Culte du dimanche',
        debut: '2026-12-20T09:00',
        fin: '2026-12-20T11:30',
        lieu: 'Temple',
        dirigeant: 'Marie Exemple',
        presents: 142,
      ),
      BureauCulte(
        id: 'c2',
        titre: 'Étude biblique',
        debut: '2026-12-23T18:30',
        fin: '2026-12-23T20:00',
        lieu: 'Salle annexe',
        dirigeant: 'Paul Exemple',
        presents: 38,
      ),
      BureauCulte(
        id: 'c3',
        titre: 'Veillée de prière',
        debut: '2026-12-25T21:00',
        fin: '2026-12-25T23:30',
        lieu: 'Temple',
        dirigeant: 'Ruth Exemple',
      ),
    ],
    visiteursLot2: const [
      BureauVisiteur(
        id: 'v1',
        nom: 'Sara Visiteuse',
        venue: '2026-12-13T09:00',
        telephone: '0700000010',
        habitation: 'Bingerville',
        salue: true,
        suivi: 'appel',
        responsableId: 'm1',
        culteId: 'c1',
      ),
      BureauVisiteur(
        id: 'v2',
        nom: 'Marc Visiteur',
        venue: '2026-12-13T09:00',
        habitation: 'Cocody',
      ),
    ],
    lignes: const {
      BureauModule.cultes: [
        BureauLigne('Culte du dimanche', 'Temple', 'dim. 20 déc. 09:00'),
      ],
    },
  );

  @override
  Future<List<BureauResultat>> rechercher(AppState etat, String q) async =>
      const [];
  @override
  Future<int> rejouerFile(AppState etat) async => 0;

  Future<BureauEcriture> _ok(String a) async {
    actions.add(a);
    return const BureauEcriture();
  }

  @override
  Future<BureauEcriture> sauverMembre(
    AppState etat, {
    String? id,
    required String nom,
    String telephone = '',
    String email = '',
    String departement = '',
    String fonction = '',
    String cellule = '',
    String statut = 'actif',
    String motif = '',
    String avant = '',
  }) => _ok('membre:$nom');
  @override
  Future<BureauEcriture> changerStatutMembre(
    AppState etat,
    String id,
    String statut,
    String motif,
    String avant,
  ) => _ok('statut:$id:$statut:$motif');
  @override
  Future<List<BureauLigne>> historiqueStatuts(AppState etat, String id) async =>
      const [BureauLigne('Membre', 'avant sympathisant · accueil', '1 déc.')];
  @override
  Future<BureauEcriture> sauverGroupe(
    AppState etat, {
    required BureauGroupeType type,
    String? id,
    required String nom,
    String detail = '',
    String responsableId = '',
    bool effacerResponsable = false,
    bool? archive,
    String motif = '',
    String avant = '',
  }) => _ok('groupe:$nom:$responsableId:$effacerResponsable:$archive');
  @override
  Future<BureauEcriture> affecterGroupe(
    AppState etat, {
    required BureauGroupeType type,
    required String membreId,
    required String groupeId,
    String? affectationId,
  }) => _ok('affectation:$membreId:$groupeId:$affectationId');
  @override
  Future<BureauEcriture> sauverCulte(
    AppState etat, {
    String? id,
    required String titre,
    required String debut,
    required String fin,
    String lieu = '',
    String dirigeant = '',
    String orateur = '',
    String theme = '',
    String motif = '',
    String avant = '',
  }) => _ok('culte:$titre:$debut:$fin');
  @override
  Future<List<String>> conflitsCulte(
    AppState etat, {
    required String debut,
    required String fin,
    String lieu = '',
    String dirigeant = '',
    String? exclureId,
  }) async => const [];
  @override
  Future<List<BureauPresence>> presencesCulte(AppState etat, String id) async =>
      const [
        BureauPresence(id: 'p1', membreId: 'm1', statut: 'present'),
        BureauPresence(id: 'p2', membreId: 'm2', statut: 'excuse'),
      ];
  @override
  Future<BureauEcriture> pointerPresence(
    AppState etat, {
    required String culteId,
    String? membreId,
    String? matricule,
    String statut = 'present',
  }) => _ok('presence:$culteId:$membreId:$matricule:$statut');
  @override
  Future<BureauEcriture> retirerPresence(AppState etat, String id) =>
      _ok('presence-retrait:$id');
  @override
  Future<BureauEcriture> sauverVisiteur(
    AppState etat, {
    String? id,
    required String nom,
    String telephone = '',
    String habitation = '',
    bool salue = false,
    String suivi = 'aucun',
    String responsableId = '',
    String culteId = '',
  }) => _ok('visiteur:$nom:$salue:$suivi');
  @override
  Future<BureauEcriture> visiteurDevientMembre(
    AppState etat,
    BureauVisiteur visiteur, {
    required bool accord,
  }) async {
    if (!accord) throw StateError('accord requis');
    return _ok('visiteur-membre:${visiteur.nom}');
  }

  @override
  Future<List<BureauHistorique>> historique(AppState etat) async => const [
    BureauHistorique(
      date: '2026-12-16T10:00',
      auteur: 'Bureau Exemple',
      action: 'Responsable nommé',
      cible: 'Accueil',
      avant: 'à nommer',
      apres: 'Marie Exemple',
      motif: 'bureau',
    ),
  ];
}

Widget _app({bool mere = true, _SourceLot2? source}) {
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
    role: 'admin_eglise',
    eglises: [Membership(church: eglise, role: 'admin_eglise')],
  );
  return ChangeNotifierProvider<AppState>.value(
    value: etat,
    child: MaterialApp(
      theme: ThemeData(useMaterial3: true, fontFamily: 'Inter'),
      home: BureauCoquille(
        source: source ?? _SourceLot2(),
        heureFixe: DateTime(2026, 12, 16, 18, 9),
      ),
    ),
  );
}

Future<void> _taille(WidgetTester tester, Size taille) async {
  tester.view.physicalSize = taille;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _capture(WidgetTester tester, String nom) async {
  await tester.runAsync(() async {
    await precacheImage(
      const AssetImage('assets/logo-e-system-pro-transparent.png'),
      tester.element(find.byType(BureauCoquille)),
    );
  });
  await tester.pumpAndSettle();
  await expectLater(
    find.byType(BureauCoquille),
    matchesGoldenFile('goldens/$nom'),
  );
}

void main() {
  test('conflit culte, chevauchement lieu dirigeant', () {
    const autre = BureauCulte(
      id: 'c1',
      titre: 'Culte',
      debut: '2026-12-20T09:00',
      fin: '2026-12-20T11:30',
      lieu: 'Temple',
      dirigeant: 'Marie',
    );
    expect(
      raisonsConflitCulte(
        debut: DateTime(2026, 12, 20, 10),
        fin: DateTime(2026, 12, 20, 12),
        autre: autre,
        lieu: 'Temple',
        dirigeant: 'Marie',
      ),
      containsAll(['chevauchement', 'même lieu', 'même dirigeant']),
    );
    expect(
      raisonsConflitCulte(
        debut: DateTime(2026, 12, 20, 11, 30),
        fin: DateTime(2026, 12, 20, 13),
        autre: autre,
      ),
      isEmpty,
    );
  });

  test('cache lot 2, aller retour hors ligne', () {
    const donnees = BureauDonnees(
      membresLot2: _membres,
      cultesLot2: [
        BureauCulte(
          id: 'c1',
          titre: 'Culte',
          debut: '2026-12-20T09:00',
          fin: '2026-12-20T11:00',
        ),
      ],
    );
    final relu = BureauDonnees.fromJson(
      jsonDecode(jsonEncode(donnees.toJson())) as Map<String, dynamic>,
    );
    expect(relu.membresLot2, hasLength(6));
    expect(relu.cultesLot2.single.fin, '2026-12-20T11:00');
  });

  test('PDF liste, en-tête et pagination', () {
    final pdf = pdfListeBureau(
      titre: 'Liste des membres',
      sousTitre: 'Église Exemple',
      colonnes: const ['Membre', 'Matricule'],
      lignes: [
        for (var i = 0; i < 50; i++) ['Membre $i', 'MEC-$i'],
      ],
    );
    final texte = latin1.decode(pdf);
    expect(texte, startsWith('%PDF-1.4'));
    expect(texte, contains('Page 2 / 2'));
    expect(texte, contains('%%EOF'));
  });

  testWidgets('membres 1440 mère, tableau dense et capture', (tester) async {
    await _taille(tester, const Size(1440, 900));
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Membres').first);
    await tester.pumpAndSettle();
    expect(find.text('Marie Exemple'), findsWidgets);
    expect(find.text('MEC-001'), findsOneWidget);
    expect(find.text('Nouveau'), findsWidgets);
    expect(find.text('PDF'), findsOneWidget);
    expect(find.textContaining('Vue : Église mère'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _capture(tester, 'bureau_lot2_membres_1440.png');
    // Fiche membre, QR présent, modification gardée.
    await tester.tap(find.text('Marie Exemple').first);
    await tester.pumpAndSettle();
    expect(find.text('Modifier'), findsOneWidget);
    expect(find.text('Historique des statuts'), findsOneWidget);
    await tester.tap(find.text('Fermer'));
    await tester.pumpAndSettle();
  });

  testWidgets('cultes 1280 tutelle, début fin présences', (tester) async {
    await _taille(tester, const Size(1280, 800));
    await tester.pumpWidget(_app(mere: false));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cultes et présences').first);
    await tester.pumpAndSettle();
    expect(find.text('Culte du dimanche'), findsWidgets);
    expect(find.text('11:30'), findsWidgets);
    expect(find.textContaining('Vue : Annexe'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _capture(tester, 'bureau_lot2_cultes_1280.png');
    await tester.tap(find.byTooltip('Présences').first);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Présences · Culte du dimanche'),
      findsOneWidget,
    );
    expect(find.text('Matricule ou QR scanné'), findsOneWidget);
    await tester.tap(find.text('Terminer'));
    await tester.pumpAndSettle();
  });

  testWidgets('groupes et visiteurs tutelle, même interface', (tester) async {
    await _taille(tester, const Size(1440, 900));
    await tester.pumpWidget(_app(mere: false));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Événements et équipes').first);
    await tester.pumpAndSettle();
    expect(find.text('Accueil'), findsWidgets);
    await tester.tap(find.text('Départements et cellules').first);
    await tester.pumpAndSettle();
    expect(find.text('Familles'), findsWidgets);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Familles'));
    await tester.pumpAndSettle();
    expect(find.text('Famille Exemple'), findsOneWidget);
    expect(find.text('CHEF DE FAMILLE'), findsWidgets);
    await _capture(tester, 'bureau_lot2_groupes_tutelle_1440.png');
    await tester.tap(find.text('Visiteurs').first);
    await tester.pumpAndSettle();
    expect(find.text('Sara Visiteuse'), findsOneWidget);
    expect(find.text('Nouveau'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
