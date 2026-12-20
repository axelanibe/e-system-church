import 'package:esystem_church/models/annexe.dart';
import 'package:esystem_church/models/rapport_annexe.dart';
import 'package:esystem_church/screens/annexe_detail_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

/// Détail annexe vu par la mère, trois colonnes fixes.
/// Tableau de bord, Finances, Membres. Bouton Modifier fixe
/// aligné, aucun flottant, lecture seule, zéro doublon.
/// Données EXEMPLE uniquement, jamais de données réelles.
class _EtatFaux extends AppState {
  _EtatFaux(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  bool get isAdmin => true;
}

const _membres = [
  AnnexeMembre(
    id: 'm1',
    fullName: 'KOFFI JEAN EXEMPLE',
    matricule: 'M-0001',
    fonction: 'Chantre',
    department: 'Louange',
    phone: '07 07 07 07 07',
  ),
  AnnexeMembre(
    id: 'm2',
    fullName: 'DIALLO MARIE EXEMPLE',
    matricule: 'M-0002',
    fonction: 'Intercesseur',
    department: 'Intercession',
    email: 'marie@exemple.ci',
  ),
  AnnexeMembre(id: 'm3', fullName: 'TRAORE PAUL EXEMPLE', matricule: 'M-0003'),
];

class _ApiAnnexe extends FauxApiService {
  _ApiAnnexe({this.vide = false});

  final bool vide;
  final List<String?> recherches = [];

  @override
  Future<AnnexeDetail> getAnnexeDetail(String id) async => const AnnexeDetail(
    id: 'annexe-1',
    code: 'ESC-ANNX01',
    name: 'Annexe EXEMPLE de Yopougon',
    city: 'Yopougon',
    status: 'active',
    membresActifs: 3,
    nombreContributions: 1,
    totalFcfa: 10000,
    depensesFcfa: 2000,
    cultes: 2,
    presences: 30,
    annonces: 1,
    modules: [],
    projection: AnnexeProjectionActivite(
      demandes: 4,
      enAttente: 1,
      projetees: 2,
      directes: 1,
      locales: 3,
      sessionsActives: 1,
      recentes: [
        AnnexeProjectionRecente(
          titre: 'Annonce EXEMPLE',
          type: 'photo',
          statut: 'projetee',
          transport: 'local',
          direct: true,
          envoyeurNom: 'Régie EXEMPLE',
          envoyeurRole: 'regie_culte',
        ),
      ],
    ),
  );

  @override
  Future<List<RapportAnnexe>> getRapportsRecus() async => const [];

  @override
  Future<AnnexeMembresPage> getAnnexeMembres(
    String id, {
    String? q,
    int limit = 50,
    int offset = 0,
  }) async {
    recherches.add(q);
    if (vide) return const AnnexeMembresPage(membres: [], total: 0);
    final filtres =
        q == null || q.isEmpty
            ? _membres
            : _membres
                .where((m) => m.fullName.contains(q.toUpperCase()))
                .toList();
    return AnnexeMembresPage(membres: filtres, total: filtres.length);
  }

  @override
  Future<AnnexeFinances> getAnnexeFinances(
    String id, {
    int limit = 20,
    int contributionsOffset = 0,
    int depensesOffset = 0,
  }) async {
    if (vide) {
      return const AnnexeFinances(
        soldeCaisseFcfa: 0,
        entreesCaisseFcfa: 0,
        sortiesCaisseFcfa: 0,
        nombreMouvementsCaisse: 0,
        totalContributionsConfirmeesFcfa: 0,
        nombreContributionsConfirmees: 0,
        depensesPayeesFcfa: 0,
        nombreDepensesPayees: 0,
        depensesContributionsConfirmeesFcfa: 0,
        totalDepensesFcfa: 0,
        contributionsRecentes: [],
        contributionsTotal: 0,
        depensesRecentes: [],
        depensesTotal: 0,
      );
    }
    return AnnexeFinances(
      soldeCaisseFcfa: 8000,
      entreesCaisseFcfa: 10000,
      sortiesCaisseFcfa: 2000,
      nombreMouvementsCaisse: 2,
      totalContributionsConfirmeesFcfa: 10000,
      nombreContributionsConfirmees: 1,
      depensesPayeesFcfa: 2000,
      nombreDepensesPayees: 1,
      depensesContributionsConfirmeesFcfa: 0,
      totalDepensesFcfa: 2000,
      dimesFcfa: 10000,
      offrandesFcfa: 0,
      contributionsRecentes: [
        AnnexeContributionRecente(
          id: 'c1',
          type: 'dime',
          amountFcfa: 10000,
          paymentMethod: 'especes',
          status: 'confirme',
          recuNumero: 'REC-2026-0001',
          createdAt: DateTime.utc(2026, 12, 1),
          membreNom: 'KOFFI JEAN EXEMPLE',
          membreMatricule: 'M-0001',
        ),
      ],
      contributionsTotal: 1,
      depensesRecentes: [
        AnnexeDepenseRecente(
          id: 'd1',
          source: 'depense',
          libelle: 'Location de chaises EXEMPLE',
          montantFcfa: 2000,
          statut: 'payee',
          modePaiement: 'especes',
          reference: 'DEP-2026-0001',
          dateDepense: DateTime.utc(2026, 12, 2),
        ),
      ],
      depensesTotal: 1,
    );
  }
}

Future<void> _pomper(WidgetTester tester, _ApiAnnexe api) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: _EtatFaux(api),
      child: const MaterialApp(home: AnnexeDetailScreen(annexeId: 'annexe-1')),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('trois colonnes maquette, lecture seule', (tester) async {
    await _pomper(tester, _ApiAnnexe());
    expect(find.text('Retour'), findsOneWidget);
    expect(find.text('Tableau de bord'), findsOneWidget);
    expect(find.text('Finances'), findsOneWidget);
    expect(find.text('Membres'), findsWidgets);
    expect(find.text('Lecture seule'), findsWidgets);
    expect(find.text('Rapports reçus'), findsNothing);
    expect(find.text('Modules de l’annexe'), findsNothing);
    expect(find.text('Modifier'), findsNothing);
    expect(find.text('Solde'), findsOneWidget);
    expect(find.text('8 000 FCFA'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Projection et Direct'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Projection et Direct'), findsOneWidget);
    expect(
      find.text('Supervision mère, lecture seule. Autonomie annexe intacte.'),
      findsOneWidget,
    );
    expect(find.text('Demandes, 30 jours'), findsOneWidget);
    expect(find.text('Sessions tablette actives'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Annonce EXEMPLE'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Annonce EXEMPLE'), findsOneWidget);
    expect(find.textContaining('local · direct'), findsOneWidget);
    await tester.tap(find.text('Finances'));
    await tester.pumpAndSettle();
    expect(find.text('Dîmes'), findsOneWidget);
    expect(find.text('10 000 FCFA'), findsNWidgets(2));
    expect(find.text('Offrandes'), findsOneWidget);
    await tester.tap(find.text('Membres').first);
    await tester.pumpAndSettle();
    expect(find.text('KOFFI JEAN EXEMPLE'), findsOneWidget);
    expect(find.text('Chantre'), findsOneWidget);
    expect(find.textContaining('Ajouter'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('états vides sans écriture hors maquette', (tester) async {
    await _pomper(tester, _ApiAnnexe(vide: true));
    expect(find.text('Aucun rapport'), findsNothing);
    expect(find.text('Aucun module'), findsNothing);
    await tester.tap(find.text('Membres').first);
    await tester.pumpAndSettle();
    expect(find.text('Total'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
