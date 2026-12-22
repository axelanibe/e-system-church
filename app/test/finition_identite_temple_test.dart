import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/identite_temple_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/utils/modeles_financiers.dart';
import 'package:esystem_church/utils/organes_eglise.dart';
import 'package:esystem_church/utils/villes_pays.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

class _EtatFaux extends AppState {
  _EtatFaux(this._api);
  final ApiService _api;
  @override
  ApiService get api => _api;
  @override
  Church? get church => const Church(
      id: 'eglise-test', code: 'ESC-0001', name: 'Église de test',
      status: 'active', paysIso: 'CI', commune: 'Abidjan', devise: 'FCFA');
}

void main() {
  test('nom temple 24, choix au-delà, abréviation par défaut', () {
    expect(nomAfficheEglise(nomComplet: 'Nom complet', nomTemple: 'Temple Béthel'), 'Temple Béthel');
    expect(
        nomAfficheEglise(
            nomComplet: 'Nom complet',
            nomTemple: 'Temple de la Grâce et de la Gloire Divine',
            templeReduit: 'Temple Grâce',
            abreviation: 'TGD'),
        'TGD');
    expect(
        nomAfficheEglise(
            nomComplet: 'Nom complet',
            nomTemple: 'Temple de la Grâce et de la Gloire Divine',
            templeReduit: 'Temple Grâce',
            abreviation: 'TGD',
            prefereTempleReduit: true),
        'Temple Grâce');
  });

  test('modèle financier proposé par pays, générique sinon', () {
    expect(modeleFinancierPropose('CI'), 'sycebnl');
    expect(modeleFinancierPropose('SN'), 'generique');
    expect(modeleFinancierPropose('CA'), 'canada_t3010');
    expect(modeleFinancierPropose('FR'), 'france_comptes');
    expect(modeleFinancierPropose('GB'), 'royaume_uni_annual_return');
    expect(modeleFinancierPropose('US'), 'etats_unis_eglise');
    expect(modeleFinancierPropose('JP'), 'japon_personne_morale_religieuse');
    expect(modeleFinancierPropose('ZZ'), 'generique');
    expect(modeleFinancierParCode('canada_t3010').source, contains('canada.ca'));
    expect(villesPourPays('CI'), contains('Abidjan'));
    expect(drapeauPays('CI'), isNotEmpty);
    expect(deviseParPays['CA'], 'CAD');
  });

  testWidgets('écran identité temple à 390px', (tester) async {
    final api = FauxApiService();
    await tester.runAsync(() => api.login(identifiant: DemoAccounts.adminEmail, password: 'demo1234'));
    // Session dans le faux état, église de démonstration.
    final etat = _EtatFaux(api);
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: etat),
        ChangeNotifierProvider<PreferencesLocales>.value(value: PreferencesLocales()),
      ],
      child: const MaterialApp(home: IdentiteTempleScreen()),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Identité du temple'), findsOneWidget);
    expect(find.text('Nom du temple'), findsOneWidget);
    expect(find.textContaining('/ 24'), findsOneWidget);
    expect(find.text('Aperçu'), findsOneWidget);
    expect(find.text('Pays'), findsOneWidget);
    expect(find.text('Commune'), findsOneWidget);
    expect(find.text('Enregistrer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
