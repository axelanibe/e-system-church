import 'dart:convert';
import 'dart:typed_data';

import 'package:esystem_church/bureau/bureau_app.dart';
import 'package:esystem_church/bureau/bureau_modele.dart';
import 'package:esystem_church/bureau/bureau_source.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/services/impression_pdf.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

/// Données fictives de test seulement, libellées Exemple.
const _ecritures = [
  BureauEcritureComptable(
    id: 'e1',
    date: '2026-12-07',
    libelle: 'Dîme',
    detail: 'Exemple décembre',
    type: 'dime',
    statut: 'en_attente',
    montantSigne: 125000,
    canal: 'wave',
    membre: 'Marie Exemple',
    matricule: 'MEC-001',
    membreId: 'm1',
    origine: 'contribution',
  ),
  BureauEcritureComptable(
    id: 'e2',
    date: '2026-12-06',
    libelle: 'Offrande',
    detail: 'Exemple culte',
    type: 'offrande',
    statut: 'confirme',
    montantSigne: 210000,
    canal: 'especes',
    recu: 'REC-2026-0001',
    origine: 'contribution',
  ),
  BureauEcritureComptable(
    id: 'e3',
    date: '2026-12-05',
    libelle: 'Loyer Exemple',
    type: 'depense',
    statut: 'soumise',
    montantSigne: -90000,
    canal: 'virement',
    reference: 'DEP-2026-0001',
    origine: 'depense',
  ),
  BureauEcritureComptable(
    id: 'e4',
    date: '2026-11-16',
    libelle: 'Don',
    detail: 'Exemple novembre',
    type: 'don',
    statut: 'confirme',
    montantSigne: 80000,
    canal: 'orange_money',
    membre: 'Jean Exemple',
    matricule: 'MEC-002',
    recu: 'REC-2026-0002',
    origine: 'contribution',
  ),
  BureauEcritureComptable(
    id: 'e5',
    date: '2026-11-10',
    libelle: 'Transport Exemple',
    type: 'depense',
    statut: 'payee',
    montantSigne: -35000,
    canal: 'especes',
    origine: 'depense',
  ),
  BureauEcritureComptable(
    id: 'e6',
    date: '2026-12-04',
    libelle: 'Refus Exemple',
    type: 'depense',
    statut: 'refusee',
    montantSigne: -50000,
    origine: 'depense',
  ),
  BureauEcritureComptable(
    id: 'e7',
    date: '2026-12-03',
    libelle: 'Annulation Exemple',
    type: 'don',
    statut: 'annule',
    montantSigne: 60000,
    origine: 'contribution',
  ),
  BureauEcritureComptable(
    id: 'e8',
    date: '2025-12-07',
    libelle: 'Offrande',
    detail: 'Exemple 2025',
    type: 'offrande',
    statut: 'confirme',
    montantSigne: 100000,
    canal: 'especes',
    recu: 'REC-2025-0001',
    origine: 'contribution',
  ),
  BureauEcritureComptable(
    id: 'c1',
    date: '2026-12-06',
    libelle: 'Entrée Exemple',
    type: 'entree',
    statut: 'enregistree',
    montantSigne: 210000,
    canal: 'especes',
    origine: 'caisse',
  ),
  BureauEcritureComptable(
    id: 'c2',
    date: '2026-12-05',
    libelle: 'Sortie Exemple',
    type: 'sortie',
    statut: 'enregistree',
    montantSigne: -20000,
    canal: 'especes',
    origine: 'caisse',
  ),
];

BureauResumeSycebnl _resume(int annee) => BureauResumeSycebnl(
  annee: annee,
  produitsExploitation: annee == 2026 ? 415000 : 100000,
  chargesExploitation: annee == 2026 ? 125000 : 40000,
  actifImmobilise: 500000,
  actifCirculant: 30000,
  tresorerieActif: annee == 2026 ? 390000 : 100000,
  fondsPropres: annee == 2026 ? 900000 : 610000,
  dettes: 20000,
  notesRedigees: 3,
);

class _SourceLot3 implements BureauSource, BureauSourceLot3 {
  final List<String> actions = [];

  @override
  Future<BureauDonnees> charger(AppState etat) async => BureauDonnees(
    synchroniseLe: DateTime(2026, 12, 16, 18, 5),
    membresActifs: 5,
    presencesMois: 186,
    cultesMois: 8,
    recettesMois: 335000,
    depensesMois: 90000,
    membresLot2: const [
      BureauMembre(
        id: 'm1',
        nom: 'Marie Exemple',
        matricule: 'MEC-001',
        departement: 'Accueil',
      ),
      BureauMembre(
        id: 'm2',
        nom: 'Jean Exemple',
        matricule: 'MEC-002',
        departement: 'Louange',
      ),
    ],
    finances: BureauFinances(
      ecritures: _ecritures,
      caisse: const BureauCaisse(
        entrees: 400000,
        sorties: 110000,
        solde: 290000,
        mouvements: 12,
      ),
      cotisations: const [
        BureauCotisationLigne(
          membreId: 'm1',
          membre: 'Marie Exemple',
          matricule: 'MEC-001',
          du: 1000,
          paye: 1000,
          statut: 'payee',
        ),
        BureauCotisationLigne(
          membreId: 'm2',
          membre: 'Jean Exemple',
          matricule: 'MEC-002',
          du: 1000,
          paye: 500,
          reste: 500,
          statut: 'partielle',
        ),
      ],
      cotisationPeriode: '2026-12',
      cotisationMontant: 1000,
      cotisationPeriodicite: 'mensuelle',
      objectifs: const [
        BureauObjectif(
          id: 'o1',
          nom: 'Toiture Exemple',
          objectif: 1000000,
          collecte: 450000,
          pourcentage: 45,
          statut: 'active',
          fin: '2027-03-31',
          nombre: 18,
        ),
      ],
      sycebnl: _resume(2026),
      rapportMois: const [
        BureauRapportMois(mois: '2026-12', type: 'offrande', total: 210000),
      ],
    ),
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
  Future<BureauResumeSycebnl?> sycebnlAnnee(AppState etat, int annee) async {
    actions.add('sycebnl:$annee');
    return _resume(annee);
  }

  @override
  Future<BureauEcriture> creerRecette(
    AppState etat, {
    required String type,
    required int montant,
    required String canal,
    String? membreId,
    String? reference,
    String? note,
    String? date,
  }) => _ok('recette:$type:$montant:$canal:$membreId');
  @override
  Future<BureauEcriture> creerDepense(
    AppState etat, {
    required int montant,
    required String motif,
    String? canal,
    String? reference,
    String? date,
    String? fournisseur,
  }) => _ok('depense:$montant:$motif:$canal');
  @override
  Future<BureauEcriture> statutContribution(
    AppState etat,
    BureauEcritureComptable ecriture,
    String statut,
  ) => _ok('contribution:${ecriture.id}:$statut');
  @override
  Future<BureauEcriture> statutDepense(
    AppState etat,
    BureauEcritureComptable ecriture,
    String statut,
  ) => _ok('depense-statut:${ecriture.id}:$statut');
  @override
  Future<BureauEcriture> mouvementCaisse(
    AppState etat, {
    required String type,
    required int montant,
    required String motif,
    String? canal,
  }) => _ok('caisse:$type:$montant:$motif:$canal');
  @override
  Future<Uint8List> recuPdf(AppState etat, String id) async =>
      Uint8List.fromList(latin1.encode('%PDF-1.4 recu Exemple'));
  @override
  Future<Uint8List> sycebnlPdf(
    AppState etat, {
    required String etatSycebnl,
    required int annee,
  }) async => Uint8List.fromList(latin1.encode('%PDF-1.4 sycebnl'));
  @override
  Future<Uint8List> financesPdf(
    AppState etat, {
    required bool detail,
    required int annee,
  }) async => Uint8List.fromList(latin1.encode('%PDF-1.4 finances'));
}

Widget _app({bool mere = true, _SourceLot3? source, String pays = 'CI'}) {
  final eglise = Church(
    id: 'eglise-test',
    code: 'ESC-TEST',
    name: 'Église Exemple',
    status: 'active',
    nomTemple: 'Temple Exemple',
    parentChurchId: mere ? null : 'eglise-mere-test',
    paysIso: pays,
    devise: 'FCFA',
  );
  final etat = AppState.pourTests(
    api: FauxApiService()..paysRapportTest = pays,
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
      theme: BureauApp.theme,
      home: BureauCoquille(
        source: source ?? _SourceLot3(),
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
  test('années, filtre période et totaux hors refusées annulées', () {
    expect(anneesDisponibles(_ecritures, anneeCourante: 2026), [2026, 2025]);
    final decembre = filtrerEcritures(_ecritures, annee: 2026, mois: 12);
    expect(decembre, hasLength(7));
    final totaux = totauxPeriode(decembre);
    expect(totaux.recettes, 335000);
    expect(totaux.depenses, 90000);
    expect(totaux.solde, 245000);
    expect(totaux.nombre, 3);
    expect(totaux.enAttente, 2);
    final annee = totauxPeriode(filtrerEcritures(_ecritures, annee: 2026));
    expect(annee.recettes, 415000);
    expect(annee.depenses, 125000);
  });

  test('comparaison période précédente et mois réels', () {
    final comparaison = comparaisonPeriode(_ecritures, annee: 2026, mois: 12);
    expect(comparaison.precedent.recettes, 80000);
    expect(comparaison.precedent.depenses, 35000);
    expect(comparaison.moisPrecedent, 11);
    expect(pourcentageVariation(150, 100), 50);
    expect(pourcentageVariation(10, 0), isNull);
    final mois = totauxParMois(_ecritures, 2026);
    expect(mois, hasLength(12));
    expect(mois[11].recettes, 335000);
    expect(mois[0].solde, 0);
  });

  test('CSV écritures échappé', () {
    const ecritures = [
      BureauEcritureComptable(
        id: 'x',
        date: '2026-12-01',
        libelle: 'Don "Exemple", test\nligne',
        type: 'don',
        statut: 'confirme',
        montantSigne: 1000,
        canal: 'wave',
        membre: 'Marie Exemple',
        matricule: 'MEC-001',
        recu: 'REC-2026-0009',
      ),
    ];
    final csv = csvEcritures(ecritures);
    expect(csv, contains('"Don ""Exemple"", test ligne"'));
    expect(csv.split('\n'), hasLength(2));
    expect(csv, contains('"Montant signé"'));
  });

  test('cache lot 3, aller retour finances', () {
    final donnees = BureauDonnees(
      finances: BureauFinances(
        ecritures: _ecritures,
        caisse: const BureauCaisse(solde: 290000, mouvements: 12),
        cotisations: const [
          BureauCotisationLigne(
            membreId: 'm1',
            membre: 'Marie Exemple',
            matricule: 'MEC-001',
            du: 1000,
            paye: 1000,
            statut: 'payee',
          ),
        ],
        objectifs: const [
          BureauObjectif(id: 'o1', nom: 'Toiture Exemple', objectif: 1000000),
        ],
        sycebnl: _resume(2026),
      ),
    );
    final relu = BureauDonnees.fromJson(
      jsonDecode(jsonEncode(donnees.toJson())) as Map<String, dynamic>,
    );
    expect(relu.finances.ecritures, hasLength(_ecritures.length));
    expect(relu.finances.ecritures.first.recu, '');
    expect(relu.finances.caisse?.solde, 290000);
    expect(relu.finances.cotisations.single.statut, 'payee');
    expect(relu.finances.objectifs.single.nom, 'Toiture Exemple');
    expect(relu.finances.sycebnl?.resultat, 290000);
    expect(relu.finances.aValider, 2);
  });

  testWidgets('comptabilité 1440 mère, filtre année, validation', (
    tester,
  ) async {
    final source = _SourceLot3();
    await _taille(tester, const Size(1440, 900));
    await tester.pumpWidget(_app(source: source));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comptabilité').first);
    await tester.pumpAndSettle();
    expect(find.text('Journal'), findsOneWidget);
    expect(find.text('Cotisations'), findsOneWidget);
    expect(find.text('Objectifs'), findsOneWidget);
    expect(find.textContaining('Par mois'), findsOneWidget);
    expect(find.text('Marie Exemple'), findsWidgets);
    expect(find.textContaining('À traiter'), findsOneWidget);
    expect(find.textContaining('Vue : Église mère'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _capture(tester, 'bureau_lot3_comptabilite_1440.png');
    await tester.tap(find.widgetWithText(ChoiceChip, '2025'));
    await tester.pumpAndSettle();
    expect(find.text('100 000 FCFA'), findsWidgets);
    expect(find.text('415 000 FCFA'), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, '2026'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Valider').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Total :'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Valider'));
    await tester.pumpAndSettle();
    expect(source.actions, contains('contribution:e1:confirme'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('comptabilité 1280, nouvelle écriture total confirmé', (
    tester,
  ) async {
    final source = _SourceLot3();
    await _taille(tester, const Size(1280, 800));
    await tester.pumpWidget(_app(source: source));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comptabilité').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await _capture(tester, 'bureau_lot3_comptabilite_1280.png');
    await tester.tap(find.text('Nouvelle écriture'));
    await tester.pumpAndSettle();
    final champs = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(champs.at(0), '25000');
    await tester.pumpAndSettle();
    expect(find.textContaining('Total : 25 000'), findsOneWidget);
    await tester.enterText(champs.at(4), 'MEC-001');
    await tester.pumpAndSettle();
    expect(find.text('Marie Exemple'), findsWidgets);
    await tester.tap(find.text('Vérifier'));
    await tester.pumpAndSettle();
    expect(find.text('Confirmer l’écriture'), findsOneWidget);
    await tester.tap(find.text('Confirmer et enregistrer'));
    await tester.pumpAndSettle();
    expect(source.actions, contains('recette:offrande:25000:especes:m1'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('rapports 1280 tutelle, modèle verrouillé, année', (
    tester,
  ) async {
    final source = _SourceLot3();
    await _taille(tester, const Size(1280, 800));
    await tester.pumpWidget(_app(mere: false, source: source));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Rapports dirigeants'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Rapports dirigeants').first);
    await tester.pumpAndSettle();
    expect(find.text('Côte d’Ivoire, SYCEBNL'), findsOneWidget);
    expect(find.text('Verrouillé'), findsOneWidget);
    expect(find.bySemanticsLabel('Drapeau CI'), findsOneWidget);
    expect(find.textContaining('EXEMPLE'), findsNothing);
    expect(find.text('Bilan'), findsWidgets);
    expect(find.textContaining('415 000'), findsWidgets);
    expect(find.textContaining('Vue : Annexe'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _capture(tester, 'bureau_lot3_rapports_tutelle_1280.png');
    await tester.tap(find.widgetWithText(ChoiceChip, '2025'));
    await tester.pumpAndSettle();
    expect(source.actions, contains('sycebnl:2025'));
    expect(find.textContaining('100 000'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mois réels seulement, modèle Canada verrouillé', (tester) async {
    await _taille(tester, const Size(1440, 900));
    await tester.pumpWidget(_app(pays: 'CA'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comptabilité').first);
    await tester.pumpAndSettle();
    expect(find.text('Tous les mois'), findsOneWidget);
    expect(find.text('nov.'), findsWidgets);
    expect(find.text('déc.'), findsWidgets);
    expect(find.text('janv.'), findsNothing);
    expect(find.text('mars'), findsNothing);
    expect(find.text('Rapports T3010'), findsOneWidget);
    expect(find.text('Rapports SYCEBNL'), findsNothing);
    await tester.tap(find.text('nov.').first);
    await tester.pumpAndSettle();
    expect(find.text('Jean Exemple'), findsWidgets);
    expect(tester.takeException(), isNull);
    await _capture(tester, 'bureau_lot3_mois_reels_canada_1440.png');
    await tester.tap(find.text('Rapports dirigeants').first);
    await tester.pumpAndSettle();
    expect(find.text('Canada, T3010'), findsWidgets);
    expect(find.textContaining('SYCEBNL'), findsNothing);
    expect(find.text('Rapport déposé'), findsOneWidget);
    expect(find.textContaining('Dépôt T3010'), findsOneWidget);
    await tester.tap(find.text('Rapport déposé'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rapport déposé').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Rapport déposé,'), findsWidgets);
    expect(find.text('Annuler dépôt'), findsOneWidget);
    await _capture(tester, 'bureau_lot3_rapports_canada_1440.png');
  });

  testWidgets('reçu et SYCEBNL, impression directe ou PDF', (tester) async {
    final nomsImprimes = <String>[];
    moteurImpressionPourTest = (nom, octets) async {
      nomsImprimes.add(nom);
      return true;
    };
    addTearDown(() => moteurImpressionPourTest = null);
    await _taille(tester, const Size(1440, 900));
    await tester.pumpWidget(_app(source: _SourceLot3()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comptabilité').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Reçu PDF').first);
    await tester.pumpAndSettle();
    expect(find.text('Imprimer'), findsOneWidget);
    expect(find.text('Enregistrer le PDF'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Imprimer'));
    await tester.pumpAndSettle();
    expect(nomsImprimes, ['recu-REC-2026-0001']);
    expect(find.text('Impression envoyée à l’imprimante'), findsOneWidget);
    await tester.tap(find.text('Rapports dirigeants').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('PDF SYCEBNL'));
    await tester.pumpAndSettle();
    expect(find.text('Imprimer'), findsOneWidget);
    expect(find.text('Enregistrer le PDF'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Imprimer'));
    await tester.pumpAndSettle();
    expect(nomsImprimes.last, startsWith('rapport-bilan-'));
    expect(tester.takeException(), isNull);
  });
}
