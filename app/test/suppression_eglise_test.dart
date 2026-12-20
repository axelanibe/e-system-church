import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/suppression_eglise.dart';
import 'package:esystem_church/screens/cycle_eglise_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _Etat extends AppState {
  _Etat(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  Church? get church => const Church(
    id: 'mere',
    code: 'ESC-MERE01',
    codeFidele: 'ESC-F-MERE01',
    name: 'Église Lumière du Matin',
    nomTemple: 'Lumière du Matin',
    city: 'Bingerville',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );

  @override
  AppUser? get user => const AppUser(
    id: 'admin',
    fullName: 'Admin Exemple',
    email: 'admin@exemple.ci',
  );

  @override
  String? get role => 'admin_eglise';
}

class _ApiCycle extends FauxApiService {
  String cycleEtat = 'active';
  String? parentId;
  int demandes = 0;
  int desactivations = 0;
  int reactivations = 0;
  int annulations = 0;

  @override
  Future<SuppressionEgliseApercu> getCycleEglise() async {
    return SuppressionEgliseApercu(
      eglise: EgliseASupprimer(
        id: parentId == null ? 'mere' : 'tutelle',
        nom: parentId == null
            ? 'Église Lumière du Matin'
            : 'Église Grâce Abondante',
        code: parentId == null ? 'ESC-MERE01' : 'ESC-TUT001',
        parentChurchId: parentId,
        cycleEtat: cycleEtat,
        desactivationDuree: cycleEtat == 'desactivee' ? '30_jours' : null,
      ),
      annexes: parentId == null
          ? const [
              EgliseASupprimer(
                id: 'annexe',
                nom: 'Église Grâce Abondante',
                code: 'ESC-TUT001',
                parentChurchId: 'mere',
              ),
            ]
          : const [],
      comptes: const {'members': 248, 'contributions': 10},
      utilisateursSupprimes: 0,
      chiffres: const {
        'membres': 248,
        'annexes': 1,
        'factures_legales': 18,
        'finances_fcfa': 1245000,
        'admins': 3,
        'delai_grace_jours': 30,
      },
      abonnement: const {
        'plan_code': 'mission',
        'statut': 'actif',
        'date_expiration': '2026-12-31',
      },
      demandeSuppression: cycleEtat == 'suppression_en_cours'
          ? {
              'id': 'demande',
              'statut': 'en_grace',
              'effective_le': DateTime.now()
                  .add(const Duration(days: 30))
                  .toIso8601String(),
            }
          : null,
      doubleAuthentificationActive: true,
    );
  }

  @override
  Future<Map<String, dynamic>> desactiverEglise({
    required String motDePasse,
    String? code2fa,
    required String duree,
  }) async {
    desactivations++;
    cycleEtat = 'desactivee';
    return {'ok': true};
  }

  @override
  Future<Map<String, dynamic>> reactiverEglise({
    required String motDePasse,
    String? code2fa,
  }) async {
    reactivations++;
    cycleEtat = 'active';
    return {'ok': true};
  }

  @override
  Future<Map<String, dynamic>> demanderSuppressionEglise({
    required String motDePasse,
    String? code2fa,
    required String nomExact,
    String? raison,
    required bool exportFait,
    required List<Map<String, dynamic>> annexes,
  }) async {
    demandes++;
    cycleEtat = 'suppression_en_cours';
    return {'ok': true};
  }

  @override
  Future<Map<String, dynamic>> annulerSuppressionEglise({
    required String motDePasse,
    String? code2fa,
  }) async {
    annulations++;
    cycleEtat = 'active';
    return {'ok': true};
  }
}

Widget _app(_ApiCycle api, Widget enfant) {
  return ChangeNotifierProvider<AppState>.value(
    value: _Etat(api),
    child: MaterialApp(home: enfant),
  );
}

void main() {
  test('aperçu cycle lit chiffres réels et état', () {
    final apercu = SuppressionEgliseApercu.fromJson({
      'eglise': {
        'id': 'mere',
        'nom': 'Église Lumière du Matin',
        'code': 'ESC-MERE01',
        'cycle_etat': 'suppression_en_cours',
      },
      'annexes': [],
      'comptes': {'members': 248},
      'utilisateurs_supprimes': 0,
      'chiffres': {'membres': 248, 'factures_legales': 18},
      'double_authentification_active': true,
    });
    expect(apercu.eglise.cycleEtat, 'suppression_en_cours');
    expect(apercu.chiffre('membres'), 248);
    expect(apercu.doubleAuthentificationActive, isTrue);
  });

  testWidgets('mère zone danger puis conséquences export annexes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _ApiCycle();
    await tester.pumpWidget(_app(api, const CycleEgliseScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Paramètres de l’église'), findsWidgets);
    expect(find.text('Zone danger'), findsOneWidget);
    expect(find.textContaining('mère ne les supprime plus'), findsOneWidget);
    await expectLater(
      find.byType(CycleEgliseScreen),
      matchesGoldenFile('goldens/cycle_eglise_parametres_390.png'),
    );

    await tester.ensureVisible(find.text('Supprimer l’église'));
    await tester.tap(find.text('Supprimer l’église'));
    await tester.pumpAndSettle();
    expect(find.text('Conséquences réelles'), findsOneWidget);
    expect(find.text('248'), findsWidgets);
    expect(find.text('Exporter les données'), findsOneWidget);
    expect(find.text('Détacher les annexes'), findsOneWidget);
    await expectLater(
      find.byType(CycleEgliseScreen),
      matchesGoldenFile('goldens/cycle_eglise_etape1_390.png'),
    );

    await tester.scrollUntilVisible(
      find.text('Continuer'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(
      find.text('Export non fait. Touchez encore Continuer pour passer sans export.'),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.text('Continuer'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(find.text('Raison facultative'), findsOneWidget);
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(find.text('Vérification sécurité'), findsOneWidget);
    expect(find.text('Code de double authentification'), findsOneWidget);
  });

  testWidgets('tutelle autonomie désactivation réactivation', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _ApiCycle()..parentId = 'mere';
    await tester.pumpWidget(_app(api, const CycleEgliseScreen()));
    await tester.pumpAndSettle();
    expect(find.textContaining('Aucun accord de la mère requis'), findsOneWidget);
    await tester.ensureVisible(find.text('Désactiver temporairement'));
    await tester.tap(find.text('Désactiver temporairement'));
    await tester.pumpAndSettle();
    expect(find.text('Durée prévue'), findsOneWidget);
    await tester.ensureVisible(find.text('Désactiver maintenant'));
    await tester.tap(find.text('Désactiver maintenant'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Test1234!');
    await tester.enterText(find.byType(TextField).at(1), '123456');
    await tester.tap(find.text('Confirmer'));
    await tester.pumpAndSettle();
    expect(api.desactivations, 1);
    expect(find.text('Église désactivée'), findsWidgets);
  });

  testWidgets('grâce annulation et bureau 1440', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _ApiCycle()..cycleEtat = 'suppression_en_cours';
    await tester.pumpWidget(_app(api, const CycleEgliseScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Délai de grâce'), findsOneWidget);
    expect(find.text('30 jours'), findsOneWidget);
    await expectLater(
      find.byType(CycleEgliseScreen),
      matchesGoldenFile('goldens/cycle_eglise_grace_1440.png'),
    );
    await tester.ensureVisible(find.text('Annuler la suppression'));
    await tester.tap(find.text('Annuler la suppression'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Test1234!');
    await tester.enterText(find.byType(TextField).at(1), '123456');
    await tester.tap(find.text('Confirmer'));
    await tester.pumpAndSettle();
    expect(api.annulations, 1);
  });

  testWidgets('Plateforme motif suspension contestation suppression', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _ApiCycle();
    await tester.pumpWidget(
      _app(
        api,
        const PlateformeCycleEgliseScreen(
          egliseId: 'tutelle',
          nom: 'Église Grâce Abondante',
          code: 'ESC-TUT001',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Suppression urgence fraude'), findsWidgets);
    expect(find.text('Suspendre immédiatement'), findsOneWidget);
    expect(find.text('Accepter contestation'), findsOneWidget);
    expect(find.text('Supprimer après examen'), findsOneWidget);
    await expectLater(
      find.byType(PlateformeCycleEgliseScreen),
      matchesGoldenFile('goldens/cycle_eglise_plateforme_390.png'),
    );
  });
}
