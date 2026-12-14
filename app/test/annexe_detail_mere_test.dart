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
    // Pagination simulée : deux par page, suite par nextOffset.
    final page = filtres.skip(offset).take(2).toList();
    final suite = offset + page.length;
    return AnnexeMembresPage(
      membres: page,
      total: filtres.length,
      nextOffset: suite < filtres.length ? suite : null,
    );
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
  testWidgets('trois colonnes fixes, contenu complet, zéro doublon', (
    tester,
  ) async {
    await _pomper(tester, _ApiAnnexe());

    // Zone fixe : identité, Modifier aligné, trois colonnes.
    expect(find.text('Retour'), findsOneWidget);
    expect(find.text('Annexe EXEMPLE de Yopougon'), findsOneWidget);
    expect(find.text('Lecture seule'), findsOneWidget);
    expect(find.text('Modifier'), findsOneWidget);
    expect(find.text('Tableau de bord'), findsOneWidget);
    expect(find.text('Finances'), findsOneWidget);
    expect(find.text('Membres'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    final boutonY = tester.getTopLeft(find.text('Modifier')).dy;
    final colonnesY = tester.getTopLeft(find.text('Tableau de bord')).dy;
    expect(boutonY, lessThan(colonnesY));
    expect(colonnesY, lessThan(400));

    // Tableau de bord par défaut, sans membres ni finances.
    expect(find.text('Rapports reçus'), findsOneWidget);
    expect(find.text('Cultes'), findsOneWidget);
    expect(find.text('Présences'), findsOneWidget);
    expect(find.text('KOFFI JEAN EXEMPLE'), findsNothing);
    expect(find.text('Solde de caisse'), findsNothing);

    // Finances : soldes, contribution et dépense récentes.
    await tester.tap(find.text('Finances'));
    await tester.pumpAndSettle();
    expect(find.text('Solde de caisse'), findsOneWidget);
    expect(find.text('8 000 FCFA'), findsOneWidget);
    expect(find.text('Contributions récentes'), findsOneWidget);
    expect(find.textContaining('Dîme · KOFFI JEAN EXEMPLE'), findsOneWidget);
    expect(find.text('10 000 FCFA'), findsWidgets);
    expect(find.text('Dépenses récentes'), findsOneWidget);
    expect(find.text('Location de chaises EXEMPLE'), findsOneWidget);
    expect(find.text('- 2 000 FCFA'), findsOneWidget);
    expect(find.text('Rapports reçus'), findsNothing);

    // Membres : nominatif, pagination par bouton pleine largeur.
    await tester.tap(find.text('Membres'));
    await tester.pumpAndSettle();
    expect(find.text('KOFFI JEAN EXEMPLE'), findsOneWidget);
    expect(find.textContaining('M-0001 · Chantre · Louange'), findsOneWidget);
    expect(find.textContaining('07 07 07 07 07'), findsOneWidget);
    expect(find.text('DIALLO MARIE EXEMPLE'), findsOneWidget);
    expect(find.textContaining('marie@exemple.ci'), findsOneWidget);
    expect(find.text('TRAORE PAUL EXEMPLE'), findsNothing);
    await tester.tap(find.text('Afficher plus de membres'));
    await tester.pumpAndSettle();
    expect(find.text('TRAORE PAUL EXEMPLE'), findsOneWidget);
    expect(find.text('Solde de caisse'), findsNothing);

    // Lecture seule : aucun bouton d'ajout.
    expect(find.textContaining('Ajouter'), findsNothing);
    expect(find.byIcon(Icons.add), findsNothing);

    // Modifier fixe ouvre la feuille Modifier et Supprimer.
    await tester.tap(find.text('Modifier'));
    await tester.pumpAndSettle();
    expect(find.text('Modifier l’annexe'), findsOneWidget);
    expect(find.text('Supprimer cette annexe'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('recherche de membre côté serveur', (tester) async {
    final api = _ApiAnnexe();
    await _pomper(tester, api);
    await tester.tap(find.text('Membres'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'DIALLO');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(api.recherches.last, 'DIALLO');
    expect(find.text('DIALLO MARIE EXEMPLE'), findsOneWidget);
    expect(find.text('KOFFI JEAN EXEMPLE'), findsNothing);
  });

  testWidgets('états vides honnêtes sans données inventées', (tester) async {
    await _pomper(tester, _ApiAnnexe(vide: true));

    await tester.tap(find.text('Membres'));
    await tester.pumpAndSettle();
    expect(find.text('Aucun membre dans cette annexe.'), findsOneWidget);
    await tester.tap(find.text('Finances'));
    await tester.pumpAndSettle();
    expect(find.text('Aucune contribution dans cette annexe.'), findsOneWidget);
    expect(find.text('Aucune dépense dans cette annexe.'), findsOneWidget);
    expect(find.text('0 FCFA'), findsWidgets);
  });
}
