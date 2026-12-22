import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/suppression_eglise.dart';
import 'package:esystem_church/screens/cycle_eglise_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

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
  int exports = 0;
  int recherches = 0;
  int contestations = 0;
  int refusProposition = 0;
  final List<String> transfertsDecides = [];
  final List<String> actionsPlateforme = [];
  final List<String> decisionsContestation = [];
  int suppressionsDefinitives = 0;
  bool erreurDefinitive = false;
  bool courrielEchec = false;
  int reprisesCourriel = 0;
  int contestationsLien = 0;
  List<Map<String, dynamic>> transferts = const [];
  bool proposition = false;
  bool suspendue = false;
  bool contestee = false;
  bool erreurExport = false;
  Completer<void>? bloqueurDesactivation;

  @override
  Future<SuppressionEgliseApercu> getCycleEglise() async {
    return SuppressionEgliseApercu(
      eglise: EgliseASupprimer(
        id: parentId == null ? 'mere' : 'tutelle',
        nom:
            parentId == null
                ? 'Église Lumière du Matin'
                : 'Église Grâce Abondante',
        code: parentId == null ? 'ESC-MERE01' : 'ESC-TUT001',
        parentChurchId: parentId,
        cycleEtat: cycleEtat,
        desactivationDuree: cycleEtat == 'desactivee' ? '30_jours' : null,
      ),
      annexes:
          parentId == null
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
      demandeSuppression:
          proposition
              ? {'id': 'demande', 'statut': 'proposee'}
              : cycleEtat == 'suppression_en_cours'
              ? {
                'id': 'demande',
                'statut': 'en_grace',
                'effective_le':
                    DateTime.now()
                        .add(const Duration(days: 30))
                        .toIso8601String(),
              }
              : suspendue
              ? {
                'id': 'demande',
                'statut': contestee ? 'contestee' : 'suspendue',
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
    if (bloqueurDesactivation != null) await bloqueurDesactivation!.future;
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

  @override
  Future<Map<String, dynamic>> exporterCycleEglise() async {
    exports++;
    if (erreurExport) throw const ApiException('Export indisponible test');
    return {'format': 'test', 'tables': <String, dynamic>{}};
  }

  @override
  Future<List<Map<String, dynamic>>> rechercherEglises(String q) async {
    recherches++;
    if (q.toLowerCase().contains('introuvable')) return const [];
    return [
      {'id': 'destination', 'nom': 'Église Destination', 'code': 'ESC-DEST01'},
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> getTransfertsAnnexeCycle() async =>
      transferts;

  @override
  Future<Map<String, dynamic>> deciderTransfertAnnexeCycle(
    String id, {
    required bool accepter,
  }) async {
    transfertsDecides.add('$id:$accepter');
    transferts = const [];
    return {'ok': true};
  }

  @override
  Future<Map<String, dynamic>> refuserPropositionSuppression() async {
    refusProposition++;
    proposition = false;
    return {'ok': true};
  }

  @override
  Future<Map<String, dynamic>> contesterSuspensionEglise(String motif) async {
    contestations++;
    contestee = true;
    return {'ok': true};
  }

  @override
  Future<Map<String, dynamic>> supprimerDefinitivementPlateforme(
    String egliseId, {
    required String motDePasse,
    String? code2fa,
    required String codeExact,
    String? destinationRattachementId,
  }) async {
    suppressionsDefinitives++;
    if (erreurDefinitive) {
      throw const ApiException('Destination rattachement invalide test');
    }
    return {
      'ok': true,
      'executee': false,
      'statut': 'en_grace',
      'effective_le': '2027-01-20T00:00:00.000Z',
      'annexes_detachees': 0,
      'destination_rattachement_code': 'ESC-3704',
      'courriel_suppression': {
        'statut': courrielEchec ? 'echec' : 'envoye',
        'reprise': courrielEchec,
      },
    };
  }

  @override
  Future<Map<String, dynamic>> reprendreCourrielsSuppressionPlateforme() async {
    reprisesCourriel++;
    courrielEchec = false;
    return {
      'ok': true,
      'courriel_suppression': {'statut': 'envoye', 'reprise': false},
    };
  }

  @override
  Future<Map<String, dynamic>> getContestationSuppression(String token) async =>
      {
        'ok': true,
        'nom': 'Fausse Église',
        'code': 'ESC-4240',
        'statut': contestationsLien > 0 ? 'contestee' : 'en_grace',
        'effective_le': '2027-01-20T00:00:00.000Z',
      };

  @override
  Future<Map<String, dynamic>> contesterSuppressionLien(
    String token,
    String motif,
  ) async {
    contestationsLien++;
    return {'ok': true, 'statut': 'contestee'};
  }

  @override
  Future<Map<String, dynamic>> plateformeCycleEglise(
    String egliseId,
    String action, {
    required String motDePasse,
    String? code2fa,
    required String motif,
    String typeCas = 'fraude_suspectee',
    bool dangerProuve = false,
    String? nomExact,
  }) async {
    actionsPlateforme.add('$action:$typeCas:$dangerProuve');
    return {'ok': true, 'executee': action == 'suppression' && dangerProuve};
  }

  @override
  Future<Map<String, dynamic>> plateformeDecisionContestation(
    String egliseId, {
    required String decision,
    required String motif,
  }) async {
    decisionsContestation.add(decision);
    return {'ok': true};
  }
}

Widget _app(_ApiCycle api, Widget enfant) {
  return ChangeNotifierProvider<AppState>.value(
    value: _Etat(api),
    child: MaterialApp(home: enfant),
  );
}

Future<void> _toucher(WidgetTester tester, String texte) async {
  final cible = find.text(texte).first;
  await tester.scrollUntilVisible(
    cible,
    250,
    scrollable: find.byType(Scrollable).first,
    maxScrolls: 30,
  );
  await tester.ensureVisible(cible);
  await tester.pumpAndSettle();
  if (tester.getCenter(cible).dy > 760) {
    await tester.drag(find.byType(ListView).first, const Offset(0, -500));
    await tester.pumpAndSettle();
  }
  await tester.tap(cible);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 450));
}

Future<void> _toucherExport(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await _toucher(tester, 'Exporter les données');
  await tester.pump(const Duration(seconds: 5));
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

    await tester.ensureVisible(find.text('Supprimer l’église'));
    await tester.tap(find.text('Supprimer l’église'));
    await tester.pumpAndSettle();
    expect(find.text('Conséquences réelles'), findsOneWidget);
    expect(find.text('248'), findsWidgets);
    expect(find.text('Exporter les données'), findsOneWidget);
    expect(find.text('Détacher les annexes'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Continuer'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Export non fait. Touchez encore Continuer pour passer sans export.',
      ),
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
    expect(
      find.textContaining('Aucun accord de la mère requis'),
      findsOneWidget,
    );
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
    expect(find.text('Suppression ordinaire'), findsNothing);
    expect(find.text('Programmer la suppression'), findsNothing);
  });

  testWidgets('boutons transfert proposition désactivation réactivation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api =
        _ApiCycle()
          ..transferts = [
            {'id': 'transfert-1', 'annexe_nom': 'Annexe Un'},
          ];
    await tester.pumpWidget(_app(api, const CycleEgliseScreen()));
    await tester.pumpAndSettle();
    await _toucher(tester, 'Accepter le transfert');
    expect(api.transfertsDecides, ['transfert-1:true']);
    expect(find.textContaining('Transfert accepté'), findsWidgets);

    api.transferts = [
      {'id': 'transfert-2', 'annexe_nom': 'Annexe Deux'},
    ];
    api.proposition = true;
    await tester.pumpWidget(_app(api, CycleEgliseScreen(key: UniqueKey())));
    await tester.pumpAndSettle();
    await _toucher(tester, 'Refuser');
    expect(api.transfertsDecides.last, 'transfert-2:false');
    await tester.pumpWidget(_app(api, CycleEgliseScreen(key: UniqueKey())));
    await tester.pumpAndSettle();
    await _toucher(tester, 'Refuser la proposition');
    expect(api.refusProposition, 1);
    expect(find.text('Refuser la proposition'), findsNothing);

    await _toucher(tester, 'Désactiver temporairement');
    for (final duree in ['7 jours', 'Sans date de retour', '30 jours']) {
      await _toucher(tester, duree);
    }
    await _toucher(tester, 'Retour');
    expect(find.text('Zone danger'), findsOneWidget);
    await _toucher(tester, 'Désactiver temporairement');
    api.bloqueurDesactivation = Completer<void>();
    await _toucher(tester, 'Désactiver maintenant');
    await tester.enterText(find.byType(TextField).first, 'Test1234!');
    await tester.enterText(find.byType(TextField).at(1), '123456');
    await tester.tap(find.text('Confirmer'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Désactivation…'), findsOneWidget);
    final bouton = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Désactivation…'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(bouton.onPressed, isNull);
    api.bloqueurDesactivation!.complete();
    api.bloqueurDesactivation = null;
    await tester.pumpAndSettle();
    expect(find.text('Église désactivée'), findsWidgets);
    await _toucher(tester, 'Supprimer plutôt');
    expect(find.text('Conséquences réelles'), findsOneWidget);
    await _toucher(tester, 'Retour');

    api.cycleEtat = 'desactivee';
    await tester.pumpWidget(_app(api, CycleEgliseScreen(key: UniqueKey())));
    await tester.pumpAndSettle();
    await _toucher(tester, 'Réactiver l’église');
    await tester.tap(find.text('Retour').last);
    await tester.pumpAndSettle();
    expect(api.reactivations, 0);
    expect(find.textContaining('Annulé'), findsNothing);
    await _toucher(tester, 'Réactiver l’église');
    await tester.enterText(find.byType(TextField).first, 'Test1234!');
    await tester.enterText(find.byType(TextField).at(1), '123456');
    await tester.tap(find.text('Confirmer'));
    await tester.pumpAndSettle();
    expect(api.reactivations, 1);
  });

  testWidgets('boutons suppression annexes destination export erreurs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var partageResultat = ShareResultStatus.dismissed;
    final api = _ApiCycle();
    await tester.pumpWidget(
      _app(
        api,
        CycleEgliseScreen(
          partagerExport:
              (bytes, code, nom) async => ShareResult('', partageResultat),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _toucher(tester, 'Supprimer l’église');
    await _toucher(tester, 'Transférer les annexes');
    await _toucher(tester, 'Continuer');
    expect(
      find.text('Choisissez l’église mère destination avant de continuer.'),
      findsOneWidget,
    );
    await _toucher(tester, 'Rechercher la destination');
    expect(find.textContaining('Écrivez le nom ou le code'), findsWidgets);
    await tester.enterText(find.byType(TextField).first, 'introuvable');
    await _toucher(tester, 'Rechercher la destination');
    expect(find.text('Aucune église destination trouvée.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Destination');
    await _toucher(tester, 'Rechercher la destination');
    await _toucher(tester, 'Église Destination');
    expect(find.textContaining('Destination choisie'), findsOneWidget);
    await _toucher(tester, 'Supprimer chaque annexe séparément');
    expect(find.textContaining('propre demande'), findsOneWidget);
    await _toucher(tester, 'Détacher les annexes');

    api.erreurExport = true;
    await _toucherExport(tester);
    expect(api.exports, 1);
    expect(find.textContaining('Export indisponible'), findsWidgets);
    api.erreurExport = false;
    partageResultat = ShareResultStatus.dismissed;
    await _toucherExport(tester);
    await tester.scrollUntilVisible(
      find.textContaining('Partage annulé'),
      250,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 8,
    );
    expect(find.textContaining('Partage annulé'), findsOneWidget);
    expect(find.textContaining('Archive prête'), findsNothing);
    partageResultat = ShareResultStatus.success;
    await _toucherExport(tester);
    await tester.scrollUntilVisible(
      find.textContaining('Archive prête'),
      250,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 8,
    );
    expect(find.textContaining('Archive prête'), findsOneWidget);

    await _toucher(tester, 'Continuer');
    for (final raison in [
      'Fermeture définitive',
      'Fusion avec une autre église',
      'Doublon créé par erreur',
      'Autre raison',
    ]) {
      await _toucher(tester, raison);
    }
    await _toucher(tester, 'Désactiver plutôt');
    expect(find.text('Durée prévue'), findsOneWidget);
    await _toucher(tester, 'Retour');
    await _toucher(tester, 'Supprimer l’église');
    await _toucher(tester, 'Continuer');
    await _toucher(tester, 'Retour');
    expect(find.text('Conséquences réelles'), findsOneWidget);
    await _toucher(tester, 'Continuer');
    await _toucher(tester, 'Continuer');
    expect(find.text('Vérification sécurité'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.byType(Switch), findsNothing);
    await _toucher(tester, 'Vérifier');
    expect(find.textContaining('Mot de passe incorrect'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'Test1234!');
    await _toucher(tester, 'Vérifier');
    expect(
      find.text('Code de double authentification incorrect.'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField).at(1), '123456');
    await _toucher(tester, 'Vérifier');
    expect(find.textContaining('Nom exact attendu'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField).at(2),
      'Église Lumière du Matin',
    );
    await _toucher(tester, 'Retour');
    expect(find.text('Raison facultative'), findsOneWidget);
    await _toucher(tester, 'Continuer');
    await _toucher(tester, 'Vérifier');
    expect(find.text('Confirmation finale'), findsOneWidget);
    await _toucher(tester, 'Retour');
    expect(find.text('Vérification sécurité'), findsOneWidget);
    await _toucher(tester, 'Vérifier');
    await _toucher(tester, 'Supprimer définitivement après 30 jours');
    expect(api.demandes, 1);
    expect(find.text('Délai de grâce'), findsOneWidget);
  });

  testWidgets('boutons contestation suspension', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api =
        _ApiCycle()
          ..cycleEtat = 'suspendue_plateforme'
          ..suspendue = true;
    await tester.pumpWidget(_app(api, const CycleEgliseScreen()));
    await tester.pumpAndSettle();
    await _toucher(tester, 'Contester la suspension');
    expect(find.textContaining('Motif trop court'), findsWidgets);
    await tester.enterText(
      find.byType(TextField).first,
      'Faits précis et preuves du dossier',
    );
    await _toucher(tester, 'Contester la suspension');
    expect(api.contestations, 1);
    expect(find.textContaining('Contestation reçue'), findsWidgets);
  });

  testWidgets('boutons Plateforme tous touchés', (tester) async {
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
    await _toucher(tester, 'Suspendre immédiatement');
    expect(find.textContaining('Motif trop court'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField).at(0),
      'Faits précis et preuves du dossier',
    );
    await _toucher(tester, 'Suspendre immédiatement');
    expect(find.textContaining('Mot de passe incorrect'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(1), 'Test1234!');
    await tester.enterText(find.byType(TextField).at(2), '123456');

    await tester.ensureVisible(
      find.byType(DropdownButtonFormField<String>).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Usurpation d’identité').last);
    await tester.pumpAndSettle();
    await _toucher(tester, 'Suspendre immédiatement');
    expect(api.actionsPlateforme.last, contains('suspendre:usurpation'));
    expect(find.textContaining('Église suspendue'), findsWidgets);
    await _toucher(tester, 'Réactiver');
    expect(api.actionsPlateforme.last, contains('reactiver:'));
    await _toucher(tester, 'Supprimer après examen');
    expect(find.textContaining('Nom exact attendu'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField).at(3),
      'Église Grâce Abondante',
    );
    await _toucher(tester, 'Supprimer après examen');
    expect(api.actionsPlateforme.last, contains('suppression:'));
    expect(find.textContaining('grâce de 30 jours'), findsWidgets);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await _toucher(tester, 'Supprimer après examen');
    expect(api.actionsPlateforme.last, endsWith(':true'));
    expect(find.textContaining('exécutée'), findsWidgets);
    await _toucher(tester, 'Accepter contestation');
    await _toucher(tester, 'Refuser contestation');
    expect(api.decisionsContestation, ['acceptee', 'refusee']);
  });

  testWidgets('suppression définitive ordinaire erreurs succès', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _ApiCycle()..courrielEchec = true;
    await tester.pumpWidget(
      _app(
        api,
        const PlateformeCycleEgliseScreen(
          egliseId: 'fausse',
          nom: 'Fausse Église',
          code: 'ESC-4240',
          mode: ModeSuppressionPlateforme.ordinaire,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Suppression ordinaire'), findsWidgets);
    expect(find.text('Suppression urgence fraude'), findsNothing);
    expect(find.text('Type de cas'), findsNothing);
    expect(find.text('Suspendre immédiatement'), findsNothing);
    expect(find.textContaining('Données gardées 30 jours'), findsWidgets);
    expect(find.textContaining('Purge au jour 31'), findsWidgets);
    expect(find.textContaining('12 membres'), findsOneWidget);
    await _toucher(tester, 'Programmer la suppression');
    expect(find.textContaining('Code exact attendu'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'Test1234!');
    await tester.enterText(find.byType(TextField).at(1), '123456');
    await tester.enterText(find.byType(TextField).at(2), 'ESC-4240');
    api.erreurDefinitive = true;
    await _toucher(tester, 'Programmer la suppression');
    expect(api.suppressionsDefinitives, 1);
    expect(
      find.textContaining('Destination rattachement invalide'),
      findsWidgets,
    );
    api.erreurDefinitive = false;
    await _toucher(tester, 'Programmer la suppression');
    expect(api.suppressionsDefinitives, 2);
    expect(find.textContaining('Suppression programmée'), findsWidgets);
    expect(find.textContaining('Courriel en échec'), findsWidgets);
    await _toucher(tester, 'Reprendre le courriel');
    expect(api.reprisesCourriel, 1);
    expect(find.textContaining('Courriel de suppression envoyé'), findsWidgets);
  });

  testWidgets('lien courriel contestation suspend purge', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _ApiCycle();
    await tester.pumpWidget(
      _app(api, const ContestationSuppressionScreen(token: 'jeton-signe')),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('ESC-4240'), findsWidgets);
    await _toucher(tester, 'Contester');
    expect(find.textContaining('Motif trop court'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField).first,
      'Faits précis et preuves du dossier',
    );
    await _toucher(tester, 'Contester');
    expect(api.contestationsLien, 1);
    expect(find.textContaining('Purge suspendue'), findsWidgets);
  });
}
