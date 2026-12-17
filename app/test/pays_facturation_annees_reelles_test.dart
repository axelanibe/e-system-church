import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/contribution.dart';
import 'package:esystem_church/screens/attestations_annuelles_screen.dart';
import 'package:esystem_church/screens/attestations_screen.dart';
import 'package:esystem_church/screens/depot_sycebnl_screen.dart';
import 'package:esystem_church/screens/identite_temple_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/utils/annees_reelles.dart';
import 'package:esystem_church/utils/format.dart';
import 'package:esystem_church/widgets/selecteur_indicatif_pays.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Années réelles (dépôt SYCEBNL, attestations, attestations
/// annuelles) et pays de facturation (Identité du temple).
/// Données EXEMPLE uniquement, jamais de données réelles.

int get _courante => DateTime.now().year;
int get _ancienne => _courante - 7;
int get _autre => _courante - 5;

Contribution _contribution(int annee) => Contribution(
      id: 'c-$annee',
      type: 'don',
      amountFcfa: 1000,
      paymentMethod: 'especes',
      status: 'confirme',
      dateContribution: '$annee-05-01',
    );

class _ApiTest extends FauxApiService {
  int appelsFacturation = 0;
  String? dernierIso;
  DateTime? derniereDateEffet;

  @override
  Future<ContributionPage> getContributions({
    String? type,
    String? status,
  }) async =>
      ContributionPage(
        contributions: [_contribution(_ancienne), _contribution(_autre)],
        totaux: const {},
      );

  @override
  Future<Church> changerPaysFacturation({
    required String churchId,
    required String paysFacturationIso,
    required DateTime dateEffet,
  }) async {
    appelsFacturation++;
    dernierIso = paysFacturationIso;
    derniereDateEffet = dateEffet;
    return Church(
      id: churchId,
      code: 'ESC-0001',
      name: 'Église de test',
      status: 'active',
      paysIso: 'CI',
      paysFacturationIso: paysFacturationIso,
      paysFacturationDate: dateEffet,
    );
  }
}

class _EtatFaux extends AppState {
  _EtatFaux(this._api, this._eglise);

  final ApiService _api;
  final Church? _eglise;

  @override
  ApiService get api => _api;

  @override
  Church? get church => _eglise;

  @override
  Future<void> refreshMe() async {}
}

Church _eglise({String? parentChurchId}) => Church(
      id: 'eglise-test',
      code: 'ESC-0001',
      name: 'Église de test',
      parentChurchId: parentChurchId,
      status: 'active',
      paysIso: 'CI',
      commune: 'Abidjan',
      devise: 'FCFA',
      paysFacturationIso: parentChurchId == null ? 'CI' : 'CA',
      paysFacturationDate: DateTime(2025, 1, 15),
    );

Future<void> _pomper(
  WidgetTester tester,
  Widget ecran,
  _ApiTest api, {
  Church? eglise,
}) async {
  tester.view.physicalSize = const Size(390, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(
          value: _EtatFaux(api, eglise ?? _eglise()),
        ),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(home: ecran),
    ),
  );
  await tester.pumpAndSettle();
}

Future<_ApiTest> _connecter(WidgetTester tester) async {
  final api = _ApiTest();
  await tester.runAsync(
    () => api.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    ),
  );
  return api;
}

void main() {
  group('Années réelles, union, aucune retirée', () {
    test('contributions, année courante, sélection, connues', () {
      final annees = anneesReelles(
        anneesContributions: {_ancienne, _autre},
        anneeCourante: _courante,
        anneeSelectionnee: _courante - 3,
        anneesConnues: {_courante - 9},
      );
      expect(annees, [
        _courante - 9,
        _ancienne,
        _autre,
        _courante - 3,
        _courante,
      ]);
    });

    test('années des contributions, date affichée', () {
      final annees = anneesDesContributions([
        _contribution(_ancienne),
        Contribution(
          id: 'c2',
          type: 'don',
          amountFcfa: 1,
          paymentMethod: 'especes',
          status: 'confirme',
          createdAt: DateTime(_autre, 2, 1),
        ),
      ]);
      expect(annees, {_ancienne, _autre});
    });

    test('Church lit pays de facturation et date d’effet', () {
      final eglise = Church.fromJson({
        'id': 'e1',
        'code': 'ESC-0001',
        'name': 'Test',
        'status': 'active',
        'pays': 'CI',
        'pays_facturation_iso': 'CA',
        'pays_facturation_date_effet': '2026-02-01',
      });
      expect(eglise.paysIso, 'CI');
      expect(eglise.paysFacturationIso, 'CA');
      expect(eglise.paysFacturationDate, DateTime(2026, 2, 1));
    });
  });

  testWidgets('dépôt SYCEBNL, années réelles seulement', (tester) async {
    final api = await _connecter(tester);
    await _pomper(tester, const DepotSycebnlScreen(), api);
    expect(find.text('$_ancienne'), findsOneWidget);
    expect(find.text('$_autre'), findsOneWidget);
    expect(find.text('$_courante'), findsWidgets);
    expect(find.text('${_courante - 1}'), findsNothing);
    expect(find.text('${_courante - 2}'), findsNothing);
  });

  testWidgets('attestations annuelles, années réelles', (tester) async {
    final api = await _connecter(tester);
    await _pomper(tester, const AttestationsAnnuellesScreen(), api);
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    expect(find.text('$_ancienne'), findsOneWidget);
    expect(find.text('$_autre'), findsOneWidget);
    expect(find.text('${_courante - 1}'), findsNothing);
  });

  testWidgets('actes, réglages, années réelles', (tester) async {
    final api = await _connecter(tester);
    await _pomper(tester, const AttestationsScreen(), api);
    await tester.tap(find.byTooltip('Actes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Réglages Actes'));
    await tester.pumpAndSettle();
    expect(find.text('Année $_ancienne'), findsOneWidget);
    expect(find.text('Année $_autre'), findsOneWidget);
    expect(find.text('Année $_courante'), findsOneWidget);
    expect(find.text('Année ${_courante - 1}'), findsNothing);
  });

  testWidgets(
    'pays de facturation, dialogue date d’effet avant appel API',
    (tester) async {
      final api = await _connecter(tester);
      await _pomper(tester, const IdentiteTempleScreen(), api);
      await tester.scrollUntilVisible(
        find.text('Pays de facturation'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Depuis le 15/01/2025'), findsOneWidget);

      Future<void> choisirCanada() async {
        final champ = find.descendant(
          of: find.byKey(
            const ValueKey('pays-facturation-CI-0'),
          ),
          matching: find.byType(TextField),
        );
        // Après annulation, la version du sélecteur a changé.
        final cible = champ.evaluate().isNotEmpty
            ? champ
            : find.descendant(
                of: find.byKey(const ValueKey('pays-facturation-CI-1')),
                matching: find.byType(TextField),
              );
        await tester.tap(cible);
        await tester.pumpAndSettle();
        await tester.enterText(cible, 'Canada');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Canada').last);
        await tester.pumpAndSettle();
      }

      // Annulation, aucun appel, valeur revenue à Côte d’Ivoire.
      await choisirCanada();
      expect(find.text('Date d’effet'), findsOneWidget);
      expect(find.text(formatDateSeule(DateTime.now())), findsOneWidget);
      expect(api.appelsFacturation, 0);
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(api.appelsFacturation, 0);

      // Confirmation, un seul appel, après le dialogue.
      await choisirCanada();
      expect(api.appelsFacturation, 0);
      await tester.tap(find.text('Confirmer'));
      await tester.pumpAndSettle();
      expect(api.appelsFacturation, 1);
      expect(api.dernierIso, 'CA');
      expect(
        api.derniereDateEffet,
        DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day),
      );
      expect(
        find.text('Depuis le ${formatDateSeule(DateTime.now())}'),
        findsOneWidget,
      );
    },
  );

  testWidgets('annexe, pays de facturation lecture seule', (tester) async {
    final api = await _connecter(tester);
    await _pomper(
      tester,
      const IdentiteTempleScreen(),
      api,
      eglise: _eglise(parentChurchId: 'mere-1'),
    );
    await tester.scrollUntilVisible(
      find.text('Pays de facturation'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Canada'), findsOneWidget);
    expect(find.text('Défini par l’église mère.'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    // Un seul sélecteur pays, celui du temple.
    expect(find.byType(Autocomplete<IndicatifPays>), findsOneWidget);
    expect(api.appelsFacturation, 0);
  });
}
