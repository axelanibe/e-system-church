import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/menu_fidele_screen.dart';
import 'package:esystem_church/screens/parametres_fidele_screen.dart';
import 'package:esystem_church/screens/recherche_globale_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/services/verrouillage_securite.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/cartes_paiement_section.dart';
import 'package:esystem_church/widgets/paiement_paypal_sheet.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Feuille Paiement PayPal maquette, 390 px. Carte
/// enregistrée, Autre carte, champs hébergés désactivés hors
/// web, aucune saisie carte Flutter. Paramètres maquette.
/// iOS, aucune Carte, aucun Offrir.
class _Etat extends AppState {
  _Etat(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  Church? get church => const Church(
    id: 'eglise-test',
    code: 'ESC-0001',
    codeFidele: 'ESC-F-0001',
    name: 'Église Exemple',
    city: 'Abidjan',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );

  @override
  AppUser? get user =>
      const AppUser(id: 'u-test', fullName: 'Awa Koné', email: 'awa@test.ci');

  @override
  bool get isMembre => true;

  @override
  String? get role => 'membre';
}

Future<void> _pomper(WidgetTester tester, Widget ecran, _Etat etat) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: etat),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
        ChangeNotifierProvider<VerrouillageSecurite?>.value(
          value: VerrouillageSecurite(),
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
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _golden(WidgetTester tester, String nom) async {
  expect(tester.takeException(), isNull, reason: nom);
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/$nom.png'),
  );
}

void main() {
  testWidgets('feuille Paiement maquette, carte enregistrée paye, 390', (
    tester,
  ) async {
    final api = FauxApiService();
    Map<String, dynamic>? capture;
    await _pomper(
      tester,
      Scaffold(
        body: Builder(
          builder:
              (context) => Center(
                child: FilledButton(
                  onPressed: () async {
                    capture = await montrerPaiementPaypalSheet(
                      context,
                      totalLibelle: '200 000 FCFA',
                      monnaie: 'FCFA',
                      mentionBas: 'Activation immédiate',
                      creerCommande:
                          ({required enregistrerCarte, carteId}) =>
                              api.creerCommandePaypalAbonnement(
                                dureeAnnees: 1,
                                enregistrerCarte: enregistrerCarte,
                                carteId: carteId,
                              ),
                      capturerCommande: api.capturerCommandePaypalAbonnement,
                    );
                  },
                  child: const Text('Ouvrir'),
                ),
              ),
        ),
      ),
      _Etat(api),
    );
    await tester.tap(find.text('Ouvrir'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Paiement'), findsOneWidget);
    expect(find.text('Total à payer'), findsOneWidget);
    expect(find.text('200 000 FCFA'), findsWidgets);
    expect(find.text('Monnaie'), findsOneWidget);
    expect(find.text('FCFA'), findsOneWidget);
    expect(find.text('Paiement sécurisé'), findsOneWidget);
    expect(find.text('Visa •••• 4242'), findsOneWidget);
    expect(find.text('Expire 12/30'), findsOneWidget);
    expect(find.text('Autre carte'), findsOneWidget);
    expect(find.text('Numéro de carte'), findsOneWidget);
    expect(find.text('Date d’expiration'), findsOneWidget);
    expect(find.text('CVC'), findsWidgets);
    expect(find.text('Enregistrer la carte'), findsOneWidget);
    expect(find.text('Payer 200 000 FCFA'), findsOneWidget);
    expect(find.text('Activation immédiate'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(
      find.text(
        'Nouvelle carte sur le site seulement. Aucune saisie carte ici.',
      ),
      findsOneWidget,
    );

    final carte = tester.getSize(
      find.byKey(const Key('carte-enregistree-carte-1')),
    );
    expect(carte.height, greaterThanOrEqualTo(60));
    final numero = tester.getRect(find.byKey(const Key('champ-numero-paypal')));
    final expiration = tester.getRect(
      find.byKey(const Key('champ-expiration-paypal')),
    );
    final cvc = tester.getRect(find.byKey(const Key('champ-cvc-paypal')));
    expect(numero.width, greaterThan(expiration.width));
    expect(expiration.top, cvc.top);
    expect(expiration.right, lessThan(cvc.left));

    final boutonPayer = tester.widget<FilledButton>(
      find.byKey(const Key('payer-total-paypal')),
    );
    expect(boutonPayer.onPressed, isNotNull);
    await _golden(tester, 'paiement_paypal_sheet_390');

    await tester.scrollUntilVisible(
      find.byKey(const Key('payer-total-paypal')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('payer-total-paypal')));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(capture?['statut'], 'active');
    expect(api.derniereCarteId, 'carte-1');
    expect(api.dernierEnregistrerCarte, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Paramètres carte enregistrée maquette, 390', (tester) async {
    final api = FauxApiService();
    await _pomper(
      tester,
      const Scaffold(
        backgroundColor: PaletteEsc.surface,
        body: Padding(
          padding: EdgeInsets.all(14),
          child: CartesPaiementSection(),
        ),
      ),
      _Etat(api),
    );
    expect(find.text('Visa •••• 4242'), findsOneWidget);
    expect(find.text('Expire 12/30'), findsOneWidget);
    expect(find.text('Statut'), findsOneWidget);
    expect(find.text('Enregistrée'), findsOneWidget);
    expect(find.text('Supprimer la carte'), findsOneWidget);
    final supprimer = tester.getSize(
      find.byKey(const Key('supprimer-carte-carte-1')),
    );
    expect(supprimer.width, greaterThan(320));
    expect(supprimer.height, greaterThanOrEqualTo(52));
    await _golden(tester, 'parametres_carte_paypal_390');
  });

  testWidgets('Paramètres aucune carte, ajout vault seulement, 390', (
    tester,
  ) async {
    final api = FauxApiService()..cartesPaiement = [];
    await _pomper(
      tester,
      const Scaffold(
        backgroundColor: PaletteEsc.surface,
        body: Padding(
          padding: EdgeInsets.all(14),
          child: CartesPaiementSection(),
        ),
      ),
      _Etat(api),
    );
    expect(find.text('Aucune carte'), findsOneWidget);
    expect(find.text('Ajouter une carte'), findsOneWidget);
    await _golden(tester, 'parametres_aucune_carte_paypal_390');
    await tester.tap(find.text('Ajouter une carte'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Carte de paiement'), findsOneWidget);
    expect(find.text('Paiement sécurisé'), findsOneWidget);
    expect(find.text('Enregistrer la carte'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    final bouton = tester.widget<FilledButton>(
      find.byKey(const Key('payer-total-paypal')),
    );
    expect(bouton.onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('iOS, aucune Carte, aucun Offrir menu recherche', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final api = FauxApiService();
    await tester.runAsync(
      () => api.login(
        identifiant: DemoAccounts.membreEmail,
        password: DemoAccounts.password,
      ),
    );
    await _pomper(tester, const ParametresFideleScreen(), _Etat(api));
    expect(find.text('Carte de paiement'), findsNothing);
    expect(find.text('Paramètres'), findsOneWidget);

    await _pomper(tester, const MenuFideleScreen(), _Etat(api));
    expect(find.text('Offrir l’abonnement'), findsNothing);

    await _pomper(tester, const RechercheGlobaleScreen(), _Etat(api));
    expect(find.text('Offrir l’abonnement'), findsNothing);
    expect(tester.takeException(), isNull);
    debugDefaultTargetPlatformOverride = null;
  });
}
