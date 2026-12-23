import 'dart:convert';

import 'package:esystem_church/bureau/bureau_brouillons.dart';
import 'package:esystem_church/bureau/bureau_direct_commande.dart';
import 'package:esystem_church/bureau/bureau_modele.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('watchdog direct', () {
    const programme = BureauConfigDirect(
      source: BureauSourceDirect.programme,
      qualite: BureauQualiteDirect.hd720,
      destinations: [
        BureauDestinationDirect(
          plateforme: 'YouTube',
          serveur: 'rtmps://a.rtmps.youtube.com/live2',
          cle: 'secret',
        ),
      ],
    );

    test('démarrage lent gardé, silence long repli capture', () {
      expect(
        decisionSurveillanceDirect(
          config: programme,
          depuisDemarrage: const Duration(seconds: 14),
          depuisProgression: Duration.zero,
          progressionRecue: false,
          repliDejaTente: false,
        ),
        BureauDecisionDirect.continuer,
      );
      expect(
        decisionSurveillanceDirect(
          config: programme,
          depuisDemarrage: const Duration(seconds: 15),
          depuisProgression: Duration.zero,
          progressionRecue: false,
          repliDejaTente: false,
        ),
        BureauDecisionDirect.relancerRepli,
      );
    });

    test('repli déjà tenté ou caméra, arrêt figé net', () {
      expect(
        decisionSurveillanceDirect(
          config: programme.copie(captureProgramme: 'gdigrab'),
          depuisDemarrage: const Duration(minutes: 1),
          depuisProgression: const Duration(seconds: 21),
          progressionRecue: true,
          repliDejaTente: true,
        ),
        BureauDecisionDirect.arreterFige,
      );
      expect(
        decisionSurveillanceDirect(
          config: programme,
          depuisDemarrage: const Duration(minutes: 2),
          depuisProgression: const Duration(seconds: 19),
          progressionRecue: true,
          repliDejaTente: false,
        ),
        BureauDecisionDirect.continuer,
      );
    });
    test('image débit zéro, arrêt sans repli capture', () {
      expect(
        decisionSurveillanceDirect(
          config: programme,
          depuisDemarrage: const Duration(seconds: 9),
          depuisProgression: Duration.zero,
          progressionRecue: true,
          repliDejaTente: false,
          preuveRecue: false,
          debitKbps: 0,
        ),
        BureauDecisionDirect.continuer,
      );
      expect(
        decisionSurveillanceDirect(
          config: programme,
          depuisDemarrage: const Duration(seconds: 10),
          depuisProgression: Duration.zero,
          progressionRecue: true,
          repliDejaTente: false,
          preuveRecue: false,
          debitKbps: 0,
        ),
        BureauDecisionDirect.arreterFige,
      );
      expect(
        decisionSurveillanceDirect(
          config: programme,
          depuisDemarrage: const Duration(minutes: 2),
          depuisProgression: Duration.zero,
          progressionRecue: true,
          repliDejaTente: false,
          preuveRecue: true,
          depuisPreuve: const Duration(seconds: 10),
          debitKbps: 0,
        ),
        BureauDecisionDirect.arreterFige,
      );
    });
  });

  group('rôles surfaces bureau', () {
    test('navigation sans doublon, portes rôle exactes', () {
      expect(navigationBureau.toSet(), hasLength(navigationBureau.length));
      expect(modulesPourRole('accueil_culte'), [BureauModule.projection]);
      expect(modulesPourRole('regie_culte'), [
        BureauModule.projection,
        BureauModule.melangeurDirect,
      ]);
      expect(modulesPourRole('membre'), [BureauModule.tableauBord]);
      expect(
        modulesPourRole('admin_eglise', estTutelle: true),
        isNot(contains(BureauModule.annexes)),
      );
    });

    test('verrous sensibles chaque rôle', () {
      for (final role in ['tresorier', 'responsable_culte', 'regie_culte']) {
        expect(accesModuleBureau(role, BureauModule.parametres), isFalse);
        expect(accesModuleBureau(role, BureauModule.personnel), isFalse);
      }
      expect(accesModuleBureau('tresorier', BureauModule.budgets), isTrue);
      expect(accesModuleBureau('tresorier', BureauModule.rapports), isTrue);
      expect(
        accesModuleBureau('admin_eglise', BureauModule.parametres),
        isTrue,
      );
      expect(accesModuleBureau(null, BureauModule.projection), isFalse);
    });
  });

  test('brouillon repris sans écraser saisie, démarrage unique', () async {
    FlutterSecureStorage.setMockInitialValues({
      'bureau_brouillon_test_stabilisation': jsonEncode({
        'champs': {'nom': 'Ancien brouillon', 'ville': 'Abidjan'},
      }),
    });
    final nom = TextEditingController(text: 'Saisie actuelle');
    final ville = TextEditingController();
    final autosave = BureauAutosave('test_stabilisation', {
      'nom': nom,
      'ville': ville,
    });
    await autosave.demarrer();
    await autosave.demarrer();
    expect(nom.text, 'Saisie actuelle');
    expect(ville.text, 'Abidjan');
    expect(autosave.restaure, isTrue);
    autosave.disposer();
    nom.dispose();
    ville.dispose();
  });
}
