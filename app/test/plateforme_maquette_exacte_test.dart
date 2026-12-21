import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/maquette/tokens.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/login_plateforme_screen.dart';
import 'package:esystem_church/screens/plateforme_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/services/verrouillage_securite.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/vitrine_esc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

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
    name: 'Ministère EXEMPLE',
    nomTemple: 'Temple EXEMPLE',
    city: 'Cocody',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );

  @override
  AppUser? get user => const AppUser(
    id: 'utilisateur-test',
    fullName: 'Axel EXEMPLE',
    email: 'axel@exemple.ci',
  );

  @override
  bool get isSuperAdmin => true;

  @override
  bool get isPlateforme => true;

  @override
  String? get role => 'super_admin';
}

class _Api extends FauxApiService {
  _Api() {
    eglisesPlateformeTest = [
      {
        'id': 'eglise-exemple',
        'nom': 'Temple Shalom EXEMPLE',
        'nom_temple': 'Temple Shalom EXEMPLE',
        'ville': 'Cocody',
        'commune': 'Cocody',
        'code': 'ESC-0001',
        'statut': 'active',
        'membres_actifs': 1,
        'abonnement_statut': 'actif',
        'abonnement_duree_annees': 3,
        'jours_restants': 22,
        'date_expiration': '2027-01-05',
        'annexes': 2,
        'created_at': '2026-01-15T10:00:00Z',
      },
    ];
    supportPlateformeTest = [
      {
        'id': 'demande-exemple-1',
        'sujet': 'Question abonnement',
        'message': 'Message fictif.',
        'eglise_nom': 'Temple Shalom EXEMPLE',
        'statut': 'nouvelle',
        'created_at': '2026-12-14T10:00:00Z',
      },
      {
        'id': 'demande-exemple-2',
        'sujet': 'Question facture',
        'message': 'Message fictif.',
        'eglise_nom': 'Temple Shalom EXEMPLE',
        'statut': 'repondue',
        'reponse': 'Réponse fictive.',
        'created_at': '2026-12-13T10:00:00Z',
      },
    ];
    facturesPlateforme = [
      {
        'id': 'facture-exemple',
        'numero': 'FAC-EXEMPLE',
        'eglise_nom': 'Temple Shalom EXEMPLE',
        'montant_fcfa': 200000,
        'devise': 'FCFA',
        'duree_annees': 1,
        'statut': 'payee',
        'created_at': DateTime.now().toIso8601String(),
      },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> getCodesPromoPlateforme() async => [
    {
      'id': 'promo-exemple',
      'code': 'EXEMPLE',
      'type_reduction': 'pourcentage',
      'valeur': 10,
      'date_fin': '2027-01-31',
      'utilisations': 3,
      'utilisations_max': 50,
      'actif': true,
    },
  ];
}

class _StockageMemoire implements StockageVerrouillage {
  final Map<String, String> valeurs = {};

  @override
  Future<String?> lire(String cle) async => valeurs[cle];

  @override
  Future<void> ecrire(String cle, String valeur) async => valeurs[cle] = valeur;

  @override
  Future<void> supprimer(String cle) async => valeurs.remove(cle);
}

Future<void> _pomper(WidgetTester tester, Widget ecran, _Api api) async {
  tester.view.physicalSize = const Size(390, 844);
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
        ChangeNotifierProvider<VerrouillageSecurite?>.value(
          value: VerrouillageSecurite(
            stockage: _StockageMemoire(),
            biometrie: const BiometrieIndisponible(),
          ),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        home: ecran,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pump(const Duration(milliseconds: 700));
}

void main() {
  testWidgets('connexion carte haut bouton dessous sans oeil', (tester) async {
    final api = _Api();
    await _pomper(tester, const LoginPlateformeScreen(), api);
    expect(find.text('Plateforme'), findsOneWidget);
    expect(find.byType(OeilMotDePasseEsc), findsNothing);
    final bouton = tester.getTopLeft(find.text('Se connecter')).dy;
    final champ = tester.getBottomLeft(find.text('Mot de passe').last).dy;
    expect(bouton, greaterThan(champ));
    expect(bouton, lessThan(620));
    expect(tester.takeException(), isNull);
  });

  testWidgets('plateforme maquette écrans principaux', (tester) async {
    final api = _Api();
    await tester.runAsync(
      () => api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      ),
    );
    await _pomper(tester, const PlateformeScreen(), api);
    expect(find.text('Bonjour Axel'), findsOneWidget);
    expect(find.text('Églises clientes'), findsOneWidget);
    expect(find.text('Essais en cours'), findsOneWidget);
    expect(find.text('Abonnements actifs'), findsOneWidget);
    expect(find.text('Revenus, 12 mois'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('accueil-nouveau-code-promo')),
      findsOneWidget,
    );
    expect(find.text('Églises récentes'), findsOneWidget);
    expect(find.text('Aucun nouveau message'), findsNothing);
    expect(find.text('Expirations proches'), findsNothing);
    expect(find.byKey(const ValueKey('periode-7_jours')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onglet-Églises')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Statut'), findsOneWidget);
    expect(find.text('Tous'), findsOneWidget);
    expect(find.text('Actif'), findsOneWidget);
    expect(find.textContaining('1 membre'), findsOneWidget);
    expect(find.textContaining('1 membres'), findsNothing);
    expect(find.text('22 j'), findsNothing);
    expect(find.text('TS'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onglet-Codes promo')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('EXEMPLE'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('codes-nouveau-code-promo')),
      findsOneWidget,
    );
    expect(find.text('Créer un code promo'), findsNothing);
    expect(
      tester
          .getTopLeft(find.byKey(const ValueKey('codes-nouveau-code-promo')))
          .dy,
      lessThan(tester.getTopLeft(find.text('EXEMPLE')).dy),
    );
    await tester.tap(find.byKey(const ValueKey('codes-nouveau-code-promo')));
    await tester.pumpAndSettle();
    expect(find.text('Retour'), findsOneWidget);
    expect(find.text('Programmer un code'), findsOneWidget);
    expect(find.text('Programmer le code'), findsOneWidget);
    await tester.tap(find.text('Retour'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('onglet-Factures')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.textContaining('Factures ('), findsOneWidget);
    expect(find.text('30 jours'), findsOneWidget);
    expect(find.text('12 mois'), findsOneWidget);
    expect(find.byKey(const ValueKey('factures-imprimer')), findsOneWidget);
    expect(find.text('Revenus, 12 mois'), findsOneWidget);
    expect(find.text('Factures émises'), findsOneWidget);
    expect(find.text('FAC-EXEMPLE'), findsOneWidget);
    expect(find.text('Payée'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onglet-Assistance')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Qui gère'), findsOneWidget);
    expect(find.byKey(const ValueKey('assistance-nommer')), findsOneWidget);
    expect(find.text('Nommer une personne'), findsNothing);
    expect(find.text('Nouveau'), findsOneWidget);
    expect(find.text('Répondu'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onglet-Menu')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Paramètres'));
    await tester.pumpAndSettle();
    expect(find.text('Sécurité'), findsOneWidget);
    expect(find.text('Rôles et responsables'), findsOneWidget);
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).last);
    expect(scaffold.backgroundColor, MaquetteTokens.surface);
    expect(tester.takeException(), isNull);
  });

  testWidgets('prolongation église fictive détail durée confirmation', (
    tester,
  ) async {
    final api = _Api();
    await tester.runAsync(
      () => api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      ),
    );
    await _pomper(tester, const PlateformeScreen(), api);
    await tester.tap(find.byKey(const ValueKey('onglet-Églises')));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.text('Temple Shalom EXEMPLE'));
    await tester.pumpAndSettle();
    expect(find.text('Prolonger'), findsOneWidget);
    await tester.tap(find.text('Prolonger'));
    await tester.pumpAndSettle();
    expect(find.text('30 jours'), findsOneWidget);
    expect(find.text('1 an'), findsOneWidget);
    expect(find.text('Confirmer'), findsOneWidget);
    await tester.tap(find.text('30 jours'));
    await tester.pump();
    await tester.tap(find.text('Confirmer'));
    await tester.pumpAndSettle();
    expect(api.eglisesPlateformeTest.first['jours_restants'], 52);
    expect(find.text('Compte prolongé.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('navigation cartes accueil pilule logo aucune porte morte', (
    tester,
  ) async {
    final api = _Api();
    await tester.runAsync(
      () => api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      ),
    );
    await _pomper(tester, const PlateformeScreen(), api);
    // Carte Églises clientes, contenu dessous.
    await tester.tap(find.byKey(const ValueKey('carte-accueil-0')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Statut'), findsOneWidget);
    // Logo, retour accueil racine propre.
    await tester.tap(find.byType(Image).first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Bonjour Axel'), findsOneWidget);
    expect(find.text('Retour'), findsNothing);
    // Carte Essais, filtre essai.
    await tester.tap(find.byKey(const ValueKey('carte-accueil-1')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Essai'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('onglet-Accueil')));
    await tester.pump(const Duration(milliseconds: 300));
    // Carte Abonnements actifs, filtre actif, détail église.
    await tester.tap(find.byKey(const ValueKey('carte-accueil-2')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Temple Shalom EXEMPLE'), findsOneWidget);
    await tester.tap(find.text('Temple Shalom EXEMPLE'));
    await tester.pumpAndSettle();
    expect(find.text('Retour'), findsOneWidget);
    expect(find.text('Nom du temple'), findsOneWidget);
    expect(find.text('Commune'), findsOneWidget);
    expect(find.text('Statut'), findsOneWidget);
    expect(find.text('Plan'), findsOneWidget);
    expect(find.text('Gratuit'), findsOneWidget);
    expect(find.text('Jours restants'), findsOneWidget);
    expect(find.text('Échéance'), findsOneWidget);
    expect(find.text('05/01/2027'), findsOneWidget);
    expect(find.text('Code'), findsOneWidget);
    expect(find.text('Annexes'), findsOneWidget);
    expect(find.text('Cliente depuis'), findsOneWidget);
    expect(find.text('15/01/2026'), findsOneWidget);
    expect(find.text('Prolonger'), findsOneWidget);
    await tester.tap(find.byTooltip('Plus'));
    await tester.pumpAndSettle();
    expect(find.text('Codes'), findsOneWidget);
    expect(find.text('Factures'), findsOneWidget);
    expect(find.text('Suppression définitive ordinaire'), findsOneWidget);
    expect(find.text('Suppression urgence fraude'), findsOneWidget);
    await tester.tapAt(const Offset(200, 80));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retour'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('onglet-Accueil')));
    await tester.pump(const Duration(milliseconds: 300));
    // Carte Revenus, factures dessous.
    await tester.tap(find.byKey(const ValueKey('carte-accueil-3')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.textContaining('Factures ('), findsOneWidget);
    // Pilule chaque icône.
    await tester.tap(find.byKey(const ValueKey('onglet-Codes promo')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(
      find.byKey(const ValueKey('codes-nouveau-code-promo')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('onglet-Assistance')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Qui gère'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('onglet-Menu')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Menu'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('onglet-Accueil')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Bonjour Axel'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('roles reglages securite copie maquette sans ecriture', (
    tester,
  ) async {
    final api = _Api();
    await tester.runAsync(
      () => api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      ),
    );
    await _pomper(tester, const PlateformeScreen(), api);
    await tester.tap(find.byKey(const ValueKey('onglet-Menu')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Paramètres'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rôles et responsables'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Retour'), findsOneWidget);
    expect(find.text('Nommer une personne'), findsOneWidget);
    expect(find.text('Super admin'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Retour'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Réglages plateforme'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Gratuit'), findsOneWidget);
    expect(find.text('50'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Base'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('5 000'), findsOneWidget);
    expect(find.text('200 000'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Grâce non renouvellement, jours'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Grâce non renouvellement, jours'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Enregistrer'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Enregistrer'));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Réglages enregistrés.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Retour'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sécurité'));
    await tester.pumpAndSettle();
    expect(find.text('Retour'), findsOneWidget);
    expect(find.text('Verrouillage'), findsOneWidget);
    expect(find.text('Déverrouillage'), findsOneWidget);
    expect(find.text('Face ID'), findsOneWidget);
    expect(find.text('Empreinte digitale'), findsOneWidget);
    expect(find.text('Code PIN seulement'), findsOneWidget);
    expect(find.text('Modifier'), findsOneWidget);
    expect(find.text('Délai de verrouillage'), findsOneWidget);
    expect(find.textContaining('Protégez'), findsNothing);
    expect(find.textContaining('biométrie n'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Repli sur le code PIN'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text("Masquer dans l'aperçu"), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Verrouiller maintenant'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Verrouiller maintenant'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('captures 390 securite roles reglages detail', (tester) async {
    final api = _Api();
    await tester.runAsync(
      () => api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      ),
    );
    await _pomper(tester, const PlateformeScreen(), api);
    await tester.tap(find.byKey(const ValueKey('onglet-Églises')));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.text('Temple Shalom EXEMPLE'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/integration_plateforme_detail_eglise_390.png'),
    );
    await tester.tap(find.text('Retour'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('onglet-Menu')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Paramètres'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sécurité'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/integration_plateforme_securite_390.png'),
    );
    await tester.tap(find.text('Retour'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rôles et responsables'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/integration_plateforme_roles_390.png'),
    );
    await tester.tap(find.text('Retour'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Réglages plateforme'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/integration_plateforme_reglages_390.png'),
    );
    for (var i = 0; i < 6; i++) {
      await tester.drag(find.byType(ListView).last, const Offset(0, -700));
      await tester.pumpAndSettle();
    }
    expect(find.text('Packs d’espace'), findsOneWidget);
    expect(find.text('Pack 5 Go, FCFA par an'), findsOneWidget);
    expect(find.text('10 000'), findsOneWidget);
    expect(find.text('18 000'), findsOneWidget);
    expect(find.text('40 000'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/integration_plateforme_packs_prix_390.png'),
    );
    expect(tester.takeException(), isNull);
  });
}
