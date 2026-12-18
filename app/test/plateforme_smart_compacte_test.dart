import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/plateforme.dart';
import 'package:esystem_church/screens/plateforme_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/services/verrouillage_securite.dart';
import 'package:esystem_church/state/app_state.dart';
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
  DateTime? dernierDebut;
  DateTime? dernierFin;
  String? codeCree;

  _Api() {
    eglisesPlateformeTest = [
      {
        'id': 'eglise-ancienne',
        'nom': 'Ancienne EXEMPLE',
        'nom_temple': 'Ancienne EXEMPLE',
        'ville': 'Bouaké',
        'commune': 'Bouaké',
        'statut': 'active',
        'abonnement_statut': 'essai',
        'jours_restants': 10,
        'created_at': '2026-01-01T10:00:00Z',
      },
      {
        'id': 'eglise-recente',
        'nom': 'Récente EXEMPLE',
        'nom_temple': 'Récente EXEMPLE',
        'ville': 'Abidjan',
        'commune': 'Abidjan',
        'statut': 'active',
        'abonnement_statut': 'essai',
        'jours_restants': 10,
        'created_at': '2026-12-01T10:00:00Z',
      },
    ];
    facturesPlateforme = [
      {
        'id': 'facture-exemple',
        'numero': 'FAC-EXEMPLE',
        'eglise_nom': 'Récente EXEMPLE',
        'montant_fcfa': 200000,
        'devise': 'FCFA',
        'duree_annees': 1,
        'statut': 'payee',
        'created_at': DateTime.now().toIso8601String(),
      },
    ];
  }

  @override
  Future<ChiffresPlateforme> getPlateforme({
    DateTime? debut,
    DateTime? fin,
  }) async {
    dernierDebut = debut;
    dernierFin = fin;
    return super.getPlateforme(debut: debut, fin: fin);
  }

  @override
  Future<Map<String, dynamic>> creerCodePromoPlateforme({
    required String code,
    required String typeReduction,
    required int valeur,
    required String dateFin,
    int? utilisationsMax,
    DateTime? debutAt,
    DateTime? finAt,
    List<String>? plansCibles,
    String? cibleEglises,
    List<String>? eglisesCibles,
    int? utilisationsMaxParEglise,
    bool? repetitionAnnuelle,
    bool? notificationActive,
    int? notificationAvantJours,
  }) async {
    codeCree = code;
    return super.creerCodePromoPlateforme(
      code: code,
      typeReduction: typeReduction,
      valeur: valeur,
      dateFin: dateFin,
      utilisationsMax: utilisationsMax,
      debutAt: debutAt,
      finAt: finAt,
      plansCibles: plansCibles,
      cibleEglises: cibleEglises,
      eglisesCibles: eglisesCibles,
      utilisationsMaxParEglise: utilisationsMaxParEglise,
      repetitionAnnuelle: repetitionAnnuelle,
      notificationActive: notificationActive,
      notificationAvantJours: notificationAvantJours,
    );
  }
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

Future<void> _pomper(WidgetTester tester, _Api api) async {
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
        home: const PlateformeScreen(),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pump(const Duration(milliseconds: 700));
}

void main() {
  testWidgets('accueil smart, période partagée, églises récentes', (
    tester,
  ) async {
    final api = _Api();
    await tester.runAsync(
      () => api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      ),
    );
    await _pomper(tester, api);

    // Récentes triées, création décroissante, statut et ville.
    expect(find.text('Églises récentes'), findsOneWidget);
    expect(find.text('Essai, Abidjan'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Récente EXEMPLE')).dy,
      lessThan(tester.getTopLeft(find.text('Ancienne EXEMPLE')).dy),
    );
    // Notifications retirées accueil, cloche seule.
    expect(find.text('Aucun nouveau message'), findsNothing);
    expect(find.text('Expirations proches'), findsNothing);
    expect(find.byKey(const ValueKey('cloche-plateforme')), findsOneWidget);

    // Période 7 jours, revenus rechargés avec bornes.
    await tester.tap(find.byKey(const ValueKey('periode-7_jours')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Revenus, 7 jours'), findsOneWidget);
    final aujourdhui = DateTime.now();
    expect(api.dernierFin!.day, aujourdhui.day);
    expect(api.dernierFin!.difference(api.dernierDebut!).inDays, 6);

    // Même période onglet factures, filtre dates cohérent.
    await tester.tap(find.byKey(const ValueKey('onglet-Factures')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Revenus, 7 jours'), findsOneWidget);
    expect(find.text('FAC-EXEMPLE'), findsOneWidget);
    expect(find.byKey(const ValueKey('factures-imprimer')), findsOneWidget);
    expect(find.text('Imprimer'), findsNothing);

    // Aujourd'hui exclut rien ici, facture du jour gardée.
    await tester.tap(find.byKey(const ValueKey('periode-aujourdhui')).last);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text("Revenus, aujourd'hui"), findsOneWidget);
    expect(find.text('FAC-EXEMPLE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nouveau code NOËL, hint NOEL, aperçu, erreurs champs', (
    tester,
  ) async {
    final api = _Api();
    await tester.runAsync(
      () => api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      ),
    );
    await _pomper(tester, api);

    // Bouton accueil, nouveau code direct.
    await tester.tap(find.byKey(const ValueKey('accueil-nouveau-code-promo')));
    await tester.pumpAndSettle();
    expect(find.text('Programmer un code'), findsOneWidget);

    // Erreurs précises sous champs après tentative.
    await tester.ensureVisible(find.byKey(const ValueKey('promo-programmer')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('promo-programmer')));
    await tester.pump();
    expect(find.text('Code obligatoire.'), findsOneWidget);
    expect(find.text('Réduction obligatoire.'), findsOneWidget);
    expect(api.codeCree, isNull);

    await tester.enterText(find.byType(TextFormField).at(0), 'NOËL');
    await tester.pump();
    expect(find.text('Accepté, enregistré comme NOEL.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(1), '150');
    await tester.pump();
    expect(find.text('Pourcentage, 1 à 100.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(1), '10');
    await tester.ensureVisible(
      find.byKey(const ValueKey('promo-form-section-plafonds')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('promo-form-section-plafonds')));
    await tester.pump();
    await tester.enterText(find.byType(TextFormField).at(2), '50');
    await tester.pump();
    expect(find.byKey(const ValueKey('apercu-code-promo')), findsOneWidget);
    expect(find.textContaining('NOEL, 10 %'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
