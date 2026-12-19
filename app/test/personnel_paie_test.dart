import 'dart:io';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/personnel_paie_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _ApiPersonnel extends FauxApiService {
  String statutPaie = 'brouillon';
  bool genere = false;
  String statutDeclaration = 'a_preparer';

  @override
  Future<Map<String, dynamic>> resumePersonnel({String? periode}) async => {
    'periode': periode,
    'effectif': 2,
    'employes': 1,
    'prestataires': 0,
    'benevoles': 1,
    'masse_brute_fcfa': 300000,
    'total_retenues_fcfa': 20000,
    'masse_nette_fcfa': 330000,
    'a_payer_fcfa': statutPaie == 'payee' ? 0 : 330000,
    'paies_brouillon': statutPaie == 'brouillon' ? 1 : 0,
    'paies_validees': statutPaie == 'validee' ? 1 : 0,
    'paies_payees': statutPaie == 'payee' ? 1 : 0,
    'declarations_a_preparer': statutDeclaration == 'a_preparer' ? 1 : 0,
  };

  @override
  Future<List<Map<String, dynamic>>> listePersonnel({
    String? q,
    String? statut,
  }) async => [
    {
      'id': 'pers-1',
      'nom': 'Pasteur Exemple',
      'fonction': 'Pasteur principal',
      'statut_contrat': 'employe',
      'actif': true,
      'contrat_actif_id': 'contrat-1',
      'contrat_salaire_brut_fcfa': 300000,
      'contrat_devise': 'FCFA',
    },
    {
      'id': 'pers-2',
      'nom': 'Bénévole Exemple',
      'fonction': 'Accueil',
      'statut_contrat': 'benevole',
      'actif': true,
      'contrat_actif_id': null,
    },
  ];

  @override
  Future<List<Map<String, dynamic>>> listePaiesPersonnel({
    String? periode,
  }) async => [
    {
      'id': 'paie-1',
      'personnel_id': 'pers-1',
      'personnel_nom': 'Pasteur Exemple',
      'periode': periode,
      'salaire_brut_fcfa': 300000,
      'total_avantages_fcfa': 50000,
      'total_retenues_fcfa': 20000,
      'net_a_payer_fcfa': 330000,
      'devise': 'FCFA',
      'statut': statutPaie,
      'bulletin_numero': statutPaie == 'payee' ? 'BUL-2026-0001' : null,
    },
  ];

  @override
  Future<Map<String, dynamic>> genererPaiesPersonnel(String periode) async {
    genere = true;
    return {'periode': periode, 'creees': 1, 'ignorees': 0, 'paies': []};
  }

  @override
  Future<Map<String, dynamic>> validerPaiePersonnel(String paieId) async {
    statutPaie = 'validee';
    return {'id': paieId, 'statut': statutPaie};
  }

  @override
  Future<Map<String, dynamic>> payerPaiePersonnel(
    String paieId, {
    required String modePaiement,
    String? datePaiement,
  }) async {
    statutPaie = 'payee';
    return {
      'id': paieId,
      'statut': statutPaie,
      'bulletin_numero': 'BUL-2026-0001',
    };
  }

  @override
  Future<List<Map<String, dynamic>>> listeDeclarationsPersonnel({
    String? annee,
  }) async => [
    {
      'id': 'decl-1',
      'periode': '2026-12',
      'pays': 'Côte d’Ivoire',
      'type_declaration': 'Déclaration mensuelle personnel',
      'statut': statutDeclaration,
      'date_limite': '2027-01-15',
      'totaux': {'masse_nette_fcfa': 330000, 'total_retenues_fcfa': 20000},
    },
  ];

  @override
  Future<Map<String, dynamic>> corrigerDeclarationPersonnel(
    String declarationId,
    Map<String, dynamic> champs,
  ) async {
    statutDeclaration = '${champs['statut']}';
    return {'id': declarationId, 'statut': statutDeclaration};
  }
}

class _Etat extends AppState {
  _Etat(this._api);
  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  Church? get church => const Church(
    id: 'eglise-test',
    code: 'ESC-0001',
    name: 'Église Test',
    status: 'active',
    paysIso: 'CA',
    country: 'Canada',
  );

  @override
  bool get isAdmin => true;
}

Future<void> _chargerPolices() async {
  final chargeur = FontLoader('Inter');
  for (final fichier in [
    'Inter-Regular.ttf',
    'Inter-Medium.ttf',
    'Inter-SemiBold.ttf',
    'Inter-Bold.ttf',
  ]) {
    final octets = await File('assets/fonts/$fichier').readAsBytes();
    chargeur.addFont(Future.value(ByteData.sublistView(octets)));
  }
  await chargeur.load();
}

Future<void> _pomper(
  WidgetTester tester,
  Widget ecran,
  _ApiPersonnel api, {
  Size taille = const Size(390, 844),
}) async {
  tester.view.physicalSize = taille;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: _Etat(api)),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        home: ecran,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  setUpAll(_chargerPolices);

  testWidgets('personnel 390 chiffres et liste', (tester) async {
    await _pomper(tester, const PersonnelPaieScreen(), _ApiPersonnel());
    expect(find.text('Personnel et paie'), findsOneWidget);
    expect(find.text('Effectif'), findsOneWidget);
    expect(find.text('Pasteur Exemple'), findsOneWidget);
    expect(find.textContaining('Employé'), findsWidgets);
    expect(find.textContaining('Bénévole'), findsWidgets);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(PersonnelPaieScreen),
      matchesGoldenFile('goldens/personnel_paie_390.png'),
    );
  });

  testWidgets('ajout personnel 390 étiquettes et statuts lisibles', (
    tester,
  ) async {
    await _pomper(tester, const PersonnelPaieScreen(), _ApiPersonnel());
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();
    expect(find.text('Ajouter au personnel'), findsOneWidget);
    expect(find.text('Nom'), findsOneWidget);
    expect(find.text('Fonction'), findsOneWidget);
    expect(find.text('Prestataire'), findsOneWidget);
    expect(find.text('Bénévole'), findsOneWidget);
    expect(find.text('Pays de déclaration'), findsOneWidget);
    expect(find.text('Canada'), findsOneWidget);
    expect(find.text('CA'), findsOneWidget);
    final nom = tester.getRect(find.widgetWithText(TextField, 'Nom complet'));
    final fonction = tester.getRect(find.text('Fonction'));
    expect(fonction.top, greaterThanOrEqualTo(nom.bottom));
    for (final statut in ['Employé', 'Prestataire', 'Bénévole']) {
      final rect = tester.getRect(find.text(statut));
      expect(rect.height, lessThan(30), reason: '$statut sur une ligne');
    }
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(BottomSheet),
      matchesGoldenFile('goldens/personnel_ajout_390.png'),
    );
  });

  testWidgets('ajout personnel logiciel 1440 lisible', (tester) async {
    await _pomper(
      tester,
      const Scaffold(body: PersonnelPaieScreen(embarque: true)),
      _ApiPersonnel(),
      taille: const Size(1440, 900),
    );
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();
    expect(find.text('Prestataire'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(BottomSheet),
      matchesGoldenFile('goldens/personnel_ajout_logiciel_1440.png'),
    );
  });

  testWidgets('ajout personnel 390 clavier statut visible', (tester) async {
    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    addTearDown(tester.view.resetViewInsets);
    await _pomper(tester, const PersonnelPaieScreen(), _ApiPersonnel());
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Nom complet'),
      'Nom Visible',
    );
    await tester.pumpAndSettle();
    expect(find.text('Nom Visible'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Statut'),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    final statut = tester.getRect(find.text('Statut'));
    expect(statut.bottom, lessThanOrEqualTo(844 - 336));
    final ajouter = tester.getRect(
      find.widgetWithText(FilledButton, 'Ajouter').last,
    );
    expect(ajouter.bottom, lessThanOrEqualTo(844 - 336 + 1));
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(BottomSheet),
      matchesGoldenFile('goldens/personnel_ajout_clavier_390.png'),
    );
  });

  testWidgets('paies générer valider payer bulletin', (tester) async {
    final api = _ApiPersonnel();
    await _pomper(tester, const PersonnelPaieScreen(), api);
    await tester.tap(find.text('Paies'));
    await tester.pumpAndSettle();
    expect(find.textContaining('330 000 FCFA'), findsWidgets);
    await tester.tap(find.text('Générer les paies'));
    await tester.pumpAndSettle();
    expect(api.genere, isTrue);
    await tester.tap(find.text('Valider'));
    await tester.pumpAndSettle();
    expect(api.statutPaie, 'validee');
    await tester.tap(find.text('Payer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Virement'));
    await tester.pumpAndSettle();
    expect(api.statutPaie, 'payee');
    expect(find.text('Bulletin PDF'), findsOneWidget);
    expect(find.textContaining('BUL-2026-0001'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('déclarations préparer', (tester) async {
    final api = _ApiPersonnel();
    await _pomper(tester, const PersonnelPaieScreen(), api);
    await tester.tap(find.text('Déclarations'));
    await tester.pumpAndSettle();
    expect(find.text('Déclaration mensuelle personnel'), findsOneWidget);
    expect(find.textContaining('Côte d’Ivoire'), findsWidgets);
    await tester.tap(find.text('Marquer préparée'));
    await tester.pumpAndSettle();
    expect(api.statutDeclaration, 'preparee');
    expect(tester.takeException(), isNull);
  });

  testWidgets('personnel logiciel 1440 embarqué', (tester) async {
    await _pomper(
      tester,
      const Scaffold(body: PersonnelPaieScreen(embarque: true)),
      _ApiPersonnel(),
      taille: const Size(1440, 900),
    );
    expect(find.text('Personnel et paie'), findsOneWidget);
    expect(find.text('Pasteur Exemple'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(PersonnelPaieScreen),
      matchesGoldenFile('goldens/personnel_paie_logiciel_1440.png'),
    );
  });
}
