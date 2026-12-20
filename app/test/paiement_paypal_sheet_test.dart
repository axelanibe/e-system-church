import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/menu_fidele_screen.dart';
import 'package:esystem_church/screens/parametres_fidele_screen.dart';
import 'package:esystem_church/screens/recherche_globale_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/paypal_card_fields.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/services/verrouillage_securite.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/cartes_paiement_section.dart';
import 'package:esystem_church/widgets/paiement_paypal_sheet.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:esystem_church/utils/plateforme.dart';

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

class _ChampsTest extends PaypalCardFieldsController {
  _ChampsTest({this.erreurPreparation, this.nomValide = true});

  final Object? erreurPreparation;
  final bool nomValide;
  Future<String> Function()? _creer;
  Future<void> Function(String id, bool vault)? _approuve;
  bool vaultSeulement = false;

  @override
  bool get disponible => true;

  @override
  bool get pret => _creer != null;

  @override
  Future<void> preparer({
    required String clientId,
    String? environnement,
    String? userIdToken,
    required bool vaultSeulement,
    required Future<String> Function() creer,
    required Future<void> Function(String id, bool vault) approuve,
    required void Function(Object erreur) erreur,
  }) async {
    if (erreurPreparation != null) throw erreurPreparation!;
    this.vaultSeulement = vaultSeulement;
    _creer = creer;
    _approuve = approuve;
  }

  @override
  Future<void> soumettre() async {
    if (!nomValide) throw StateError('Nom sur la carte requis.');
    final id = await _creer!();
    await _approuve!(id, vaultSeulement);
  }

  @override
  Widget champ(String type) {
    final texte = switch (type) {
      'name' => 'Nom sur la carte',
      'number' => '1234 1234 1234 1234',
      'expiry' => 'MM/AA',
      _ => 'CVC',
    };
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text(
          texte,
          maxLines: 1,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 16,
            color: PaletteEsc.texteSecondaire,
          ),
        ),
      ),
    );
  }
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
  // Achat site, Android simulé avec achat pour ces tests.
  setUp(() => androidSansAchatForcePourTest = false);
  tearDown(() => androidSansAchatForcePourTest = null);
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
                      totalSecondaireLibelle: '456,60 CAD',
                      monnaie: 'CAD',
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
    expect(find.text('Total PayPal'), findsOneWidget);
    expect(find.text('456,60 CAD'), findsWidgets);
    expect(find.text('Monnaie'), findsOneWidget);
    expect(find.text('CAD'), findsOneWidget);
    expect(find.text('Paiement sécurisé'), findsOneWidget);
    expect(find.text('Visa •••• 4242'), findsOneWidget);
    expect(find.text('Expire 12/30'), findsOneWidget);
    expect(find.text('Autre carte'), findsOneWidget);
    expect(find.text('Nom sur la carte'), findsWidgets);
    expect(find.byKey(const Key('champ-nom-paypal')), findsOneWidget);
    expect(find.text('Numéro de carte'), findsOneWidget);
    expect(find.text('Date d’expiration'), findsOneWidget);
    expect(find.text('CVC'), findsWidgets);
    expect(find.text('Enregistrer la carte'), findsOneWidget);
    expect(find.text('Payer 456,60 CAD'), findsOneWidget);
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
    final nom = tester.getRect(find.byKey(const Key('champ-nom-paypal')));
    final numero = tester.getRect(find.byKey(const Key('champ-numero-paypal')));
    expect(nom.height, 54);
    expect(nom.width, numero.width);
    expect(nom.bottom, lessThan(numero.top));
    final expiration = tester.getRect(
      find.byKey(const Key('champ-expiration-paypal')),
    );
    final cvc = tester.getRect(find.byKey(const Key('champ-cvc-paypal')));
    expect(numero.height, 54);
    expect(expiration.height, 54);
    expect(cvc.height, 54);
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

  test('erreur paiement propre, jamais identifiant', () {
    final message = messageErreurPaiementPropre(
      'INSTRUMENT_DECLINED debug_id=DEBUG-123 order=ORDER-456',
    );
    expect(message, 'Paiement refusé. Vérifiez la carte et réessayez.');
    expect(message, isNot(contains('DEBUG')));
    expect(message, isNot(contains('ORDER')));
    expect(
      messageErreurPaiementPropre(
        'CUSTOMER_NOT_FOUND CUST-SECRET',
        ajoutCarte: true,
      ),
      'Carte non enregistrée. Réessayez.',
    );
  });

  testWidgets('Paramètres ajout carte mock, aucun paiement, 390', (
    tester,
  ) async {
    final api = FauxApiService()..cartesPaiement = [];
    final champs = _ChampsTest();
    await _pomper(
      tester,
      Scaffold(
        backgroundColor: PaletteEsc.surface,
        body: Padding(
          padding: const EdgeInsets.all(14),
          child: CartesPaiementSection(champsTest: champs),
        ),
      ),
      _Etat(api),
    );
    await tester.tap(find.text('Ajouter une carte'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Carte de paiement'), findsOneWidget);
    expect(find.text('Nom sur la carte'), findsWidgets);
    expect(find.byKey(const Key('champ-nom-paypal')), findsOneWidget);
    expect(find.text('1234 1234 1234 1234'), findsOneWidget);
    expect(find.text('MM/AA'), findsOneWidget);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(champs.pret, isTrue);
    expect(find.byType(TextField), findsNothing);
    final bouton = tester.widget<FilledButton>(
      find.byKey(const Key('payer-total-paypal')),
    );
    expect(bouton.onPressed, isNotNull);
    await _golden(tester, 'parametres_ajout_carte_paypal_390');
    await tester.tap(find.byKey(const Key('payer-total-paypal')));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(api.appelsSetupCartePaypal, 1);
    expect(api.appelsEnregistrerCartePaypal, 1);
    expect(api.appelsCommandePaypal, 0);
    expect(api.appelsCapturePaypal, 0);
    expect(find.text('Mastercard •••• 4444'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Paramètres ajout carte erreur exacte propre, 390', (
    tester,
  ) async {
    final api = FauxApiService()..cartesPaiement = [];
    final champs = _ChampsTest(
      erreurPreparation: StateError(
        'SDK déjà chargé client=SECRET debug_id=DEBUG-123',
      ),
    );
    await _pomper(
      tester,
      Scaffold(
        backgroundColor: PaletteEsc.surface,
        body: Padding(
          padding: const EdgeInsets.all(14),
          child: CartesPaiementSection(champsTest: champs),
        ),
      ),
      _Etat(api),
    );
    await tester.tap(find.text('Ajouter une carte'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.text('Nouvelle carte indisponible pour le moment.'),
      findsOneWidget,
    );
    expect(find.textContaining('DEBUG'), findsNothing);
    expect(find.textContaining('SECRET'), findsNothing);
    final bouton = tester.widget<FilledButton>(
      find.byKey(const Key('payer-total-paypal')),
    );
    expect(bouton.onPressed, isNull);
    await _golden(tester, 'parametres_ajout_carte_erreur_390');
    expect(tester.takeException(), isNull);
  });


  testWidgets('paiement nouvelle carte, nom absent refusé, 390', (tester) async {
    final api = FauxApiService()..cartesPaiement = [];
    final champs = _ChampsTest(nomValide: false);
    await _pomper(
      tester,
      Scaffold(
        body: Builder(
          builder:
              (context) => Center(
                child: FilledButton(
                  onPressed:
                      () => montrerPaiementPaypalSheet(
                        context,
                        totalLibelle: '200 000 FCFA · 456,60 CAD',
                        monnaie: 'CAD',
                        mentionBas: 'Activation immédiate',
                        creerCommande:
                            ({required enregistrerCarte, carteId}) =>
                                api.creerCommandePaypalAbonnement(
                                  dureeAnnees: 1,
                                  enregistrerCarte: enregistrerCarte,
                                  carteId: carteId,
                                ),
                        capturerCommande: api.capturerCommandePaypalAbonnement,
                        champsTest: champs,
                      ),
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
    expect(find.text('Nom sur la carte'), findsWidgets);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(champs.pret, isTrue);
    await tester.scrollUntilVisible(
      find.byKey(const Key('payer-total-paypal')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('payer-total-paypal')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Nom sur la carte requis.'), findsOneWidget);
    expect(api.appelsCommandePaypal, 0);
    expect(api.appelsCapturePaypal, 0);
    await _golden(tester, 'paiement_nom_carte_requis_390');
  });

  testWidgets('Paramètres ajout carte, nom absent refusé, 390', (tester) async {
    final api = FauxApiService()..cartesPaiement = [];
    final champs = _ChampsTest(nomValide: false);
    await _pomper(
      tester,
      Scaffold(
        backgroundColor: PaletteEsc.surface,
        body: Padding(
          padding: const EdgeInsets.all(14),
          child: CartesPaiementSection(champsTest: champs),
        ),
      ),
      _Etat(api),
    );
    await tester.tap(find.text('Ajouter une carte'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Nom sur la carte'), findsWidgets);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(champs.pret, isTrue);
    await tester.scrollUntilVisible(
      find.byKey(const Key('payer-total-paypal')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('payer-total-paypal')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Nom sur la carte requis.'), findsOneWidget);
    expect(api.appelsSetupCartePaypal, 0);
    expect(api.appelsEnregistrerCartePaypal, 0);
    await _golden(tester, 'parametres_nom_carte_requis_390');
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
