import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/rattachement.dart';
import 'package:esystem_church/screens/identite_temple_screen.dart';
import 'package:esystem_church/screens/liste_notifications_screen.dart';
import 'package:esystem_church/screens/register_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

class _EtatTutelle extends AppState {
  _EtatTutelle(this._api, {required this.eglise});

  final ApiService _api;
  final Church eglise;

  @override
  ApiService get api => _api;

  @override
  Church? get church => eglise;

  @override
  bool get isAdmin => true;

  @override
  bool get isMembre => false;
}

class _ApiTutelle extends FauxApiService {
  List<Rattachement> recues = [];
  List<Rattachement> emises = [];
  String? codeDemande;
  bool? decision;

  @override
  Future<RattachementsResult> getRattachements() async =>
      RattachementsResult(recues: recues, emises: emises);

  @override
  Future<Map<String, dynamic>> resoudreMereTutelle(String code) async => {
    'nom': 'Église Mère Test',
    'ville': 'Abidjan',
    'code': 'ESC-1234',
  };

  @override
  Future<Rattachement> requestRattachement({
    String? parentCode,
    String? parentChurchId,
    String? codeTutelle,
    String? message,
  }) async {
    codeDemande = codeTutelle ?? parentCode;
    const demande = Rattachement(
      id: 'demande-tutelle-test',
      status: 'en_attente',
      egliseId: 'mere-test',
      egliseCode: 'ESC-1234',
      egliseNom: 'Église Mère Test',
      origine: 'code_tutelle',
      membres: 12,
      contributions: 4,
      depenses: 2,
      historique: 9,
    );
    emises = [demande];
    return demande;
  }

  @override
  Future<void> decideRattachement(
    String id, {
    required bool accept,
    String? motif,
  }) async {
    decision = accept;
    recues = [
      for (final r in recues)
        r.id == id ? r.copyWith(status: accept ? 'acceptee' : 'refusee') : r,
    ];
  }
}

Future<void> _pomper(
  WidgetTester tester,
  Widget ecran,
  AppState etat, {
  double hauteur = 1600,
}) async {
  tester.view.physicalSize = Size(390, hauteur);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: etat),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(home: ecran),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  test('isolation, doublon, annulation puis nouvelle demande', () async {
    final api = FauxApiService();
    await api.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    );

    final demande = await api.requestRattachement(parentCode: 'NA-MAR');
    expect(demande.status, 'en_attente');
    expect(demande.membres, greaterThan(0));
    await expectLater(
      api.requestRattachement(parentCode: 'NA-MAR'),
      throwsA(isA<ApiException>()),
    );

    await api.annulerRattachement(demande.id);
    final apres = await api.getRattachements();
    expect(apres.emises.single.status, 'annulee');

    final nouvelle = await api.requestRattachement(parentCode: 'NA-MAR');
    expect(nouvelle.status, 'en_attente');
    expect(nouvelle.id, isNot(demande.id));
  });

  test('refus garde autonomie, acceptation garde même église', () async {
    final api = FauxApiService();
    await api.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    );
    final recues = (await api.getRattachements()).recues;
    expect(recues.single.status, 'en_attente');

    await api.decideRattachement(recues.single.id, accept: false);
    var marcory = api.donneesPourTest.churchById(DemoIds.marcory);
    expect(marcory?.parentChurchId, isNull);

    api.donneesPourTest.rattachementsRecus.add(
      const Rattachement(
        id: 'demo-ratt-2',
        status: 'en_attente',
        egliseId: DemoIds.marcory,
        egliseCode: 'NA-MAR',
        egliseNom: 'Nouvelle Alliance — Marcory',
        membres: 8,
        contributions: 3,
        historique: 5,
      ),
    );
    await api.decideRattachement('demo-ratt-2', accept: true);
    marcory = api.donneesPourTest.churchById(DemoIds.marcory);
    expect(marcory?.id, DemoIds.marcory);
    expect(marcory?.parentChurchId, DemoIds.plateau);
  });

  testWidgets('inscription unique, autonome ou sous tutelle', (tester) async {
    final api = _ApiTutelle();
    const eglise = Church(
      id: 'autonome-test',
      code: 'ESC-9999',
      name: 'Église Autonome Test',
      status: 'active',
    );
    await _pomper(
      tester,
      const RegisterScreen(),
      _EtatTutelle(api, eglise: eglise),
      hauteur: 2400,
    );
    expect(find.text('Essai gratuit, 30 jours, sans carte'), findsOneWidget);
    expect(find.byType(Radio<bool>), findsNothing);
    expect(find.text('Église sous tutelle d’une mère'), findsNothing);
    expect(find.text('Code ou ministère'), findsWidgets);
    expect(
      find.text(
        'Sans code, ton église reste seule. Tu pourras le saisir plus tard, dans le Menu.',
      ),
      findsNothing,
    );
    expect(find.text('Retour'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('identité, demande tutelle après essai', (tester) async {
    final api = _ApiTutelle();
    const eglise = Church(
      id: 'autonome-test',
      code: 'ESC-9999',
      name: 'Église Autonome Test',
      status: 'active',
      paysIso: 'CI',
      commune: 'Abidjan',
      devise: 'FCFA',
    );
    await _pomper(
      tester,
      const IdentiteTempleScreen(),
      _EtatTutelle(api, eglise: eglise),
      hauteur: 2600,
    );
    await tester.scrollUntilVisible(
      find.text('Demander la tutelle'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Tutelle'), findsOneWidget);
    expect(find.text('Église autonome.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'ESC-T-AB12CD');
    await tester.tap(find.text('Demander la tutelle'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Église Mère Test'), findsOneWidget);
    expect(api.codeDemande, isNull);
    await tester.tap(find.text('Envoyer la demande'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(api.codeDemande, 'ESC-T-AB12CD');
    expect(find.text('Demande envoyée'), findsOneWidget);
    await tester.tap(find.text('Ouvrir mon église'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Demande en attente'), findsOneWidget);
    expect(find.textContaining('reste isolée'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('notifications mère, accepter et refuser directs', (
    tester,
  ) async {
    final api =
        _ApiTutelle()
          ..recues = [
            const Rattachement(
              id: 'demande-mere-test',
              status: 'en_attente',
              egliseId: 'annexe-test',
              egliseCode: 'ESC-8888',
              egliseNom: 'Église Annexe Test',
              origine: 'inscription',
              membres: 12,
              contributions: 4,
              depenses: 2,
              historique: 9,
            ),
          ];
    const mere = Church(
      id: 'mere-test',
      code: 'ESC-1234',
      name: 'Église Mère Test',
      status: 'active',
    );
    await _pomper(
      tester,
      const ListeNotificationsScreen(),
      _EtatTutelle(api, eglise: mere),
      hauteur: 1600,
    );
    await tester.pump(const Duration(seconds: 1));
    expect(
      find.text('Demande de tutelle de Église Annexe Test'),
      findsOneWidget,
    );
    expect(find.textContaining('12 membres'), findsOneWidget);
    expect(find.text('Accepter'), findsOneWidget);
    expect(find.text('Refuser'), findsOneWidget);
    await tester.tap(find.text('Refuser'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(seconds: 1));
    expect(api.decision, isFalse);
    expect(tester.takeException(), isNull);
  });
}
