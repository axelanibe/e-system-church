import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/fidele_home_screen.dart';
import 'package:esystem_church/screens/menu_fidele_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Lot A restes fidèle : cartes accueil sans redite, Menu
/// Favoris et Récents (maquette §1 et §5). Données EXEMPLE.
class _Etat extends AppState {
  _Etat(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  Church? get church => const Church(
    id: 'eglise-test',
    code: 'ESC-0001',
    name: 'Église EXEMPLE',
    nomTemple: 'Temple EXEMPLE',
    city: 'Ville EXEMPLE',
    commune: 'Commune EXEMPLE',
    country: 'Pays EXEMPLE',
    phone: '',
    email: '',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );

  @override
  AppUser? get user => const AppUser(
    id: 'utilisateur-test',
    fullName: 'Membre EXEMPLE',
    email: 'membre@test.ci',
  );

  @override
  bool get isAdmin => false;

  @override
  bool get isMembre => true;

  @override
  String? get role => 'membre';
}

class _StockageFaux {
  final Map<String, String> valeurs = {};

  Future<Object?> handler(MethodCall appel) async {
    final args = appel.arguments as Map?;
    final cle = args?['key'] as String?;
    switch (appel.method) {
      case 'read':
        return valeurs[cle];
      case 'write':
        valeurs[cle!] = args!['value'] as String;
        return null;
      case 'delete':
        valeurs.remove(cle);
        return null;
      case 'deleteAll':
        valeurs.clear();
        return null;
      case 'readAll':
        return Map<String, String>.from(valeurs);
      case 'containsKey':
        return valeurs.containsKey(cle);
      default:
        return null;
    }
  }
}

Future<FauxApiService> _apiMembre(WidgetTester tester) async {
  final api = FauxApiService();
  await tester.runAsync(
    () =>
        api.login(identifiant: DemoAccounts.membreEmail, password: 'demo1234'),
  );
  return api;
}

Future<void> _monter(
  WidgetTester tester,
  Widget ecran,
  ApiService api, {
  PreferencesLocales? preferences,
}) async {
  tester.view.physicalSize = const Size(390, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: _Etat(api)),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: preferences ?? PreferencesLocales(),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        home: Scaffold(body: ecran),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(seconds: 3));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  late _StockageFaux stockage;

  setUp(() {
    stockage = _StockageFaux();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, stockage.handler);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, null);
  });

  group('Persistance Menu fidèle', () {
    test('favoris et récents relus après init, inconnues écartées', () async {
      final prefs = PreferencesLocales();
      await prefs.init();
      expect(
        await prefs.basculerFavoriMenuFidele(PortesMenuFidele.priere),
        isTrue,
      );
      await prefs.enregistrerRecentMenuFidele(PortesMenuFidele.calendrier);
      await prefs.enregistrerRecentMenuFidele(PortesMenuFidele.assistant);
      await prefs.enregistrerRecentMenuFidele(PortesMenuFidele.calendrier);
      expect(prefs.menuRecentsFidele, [
        PortesMenuFidele.calendrier,
        PortesMenuFidele.assistant,
      ]);
      expect(await prefs.basculerFavoriMenuFidele('porte-inventee'), isFalse);
      await prefs.enregistrerRecentMenuFidele('porte-inventee');
      expect(prefs.menuRecentsFidele, hasLength(2));

      stockage.valeurs['menu_fidele_favoris'] =
          '${PortesMenuFidele.priere};porte-inventee;${PortesMenuFidele.priere}';
      final relues = PreferencesLocales();
      await relues.init();
      expect(relues.menuFavorisFidele, [PortesMenuFidele.priere]);
      expect(relues.menuRecentsFidele, [
        PortesMenuFidele.calendrier,
        PortesMenuFidele.assistant,
      ]);
      expect(
        await relues.basculerFavoriMenuFidele(PortesMenuFidele.priere),
        isFalse,
      );
      expect(relues.menuFavorisFidele, isEmpty);
    });
  });

  group('Accueil fidèle', () {
    testWidgets('sans thème : pas de surtitre redite, vides deux mots', (
      tester,
    ) async {
      final api = await _apiMembre(tester);
      api.definirActivites(const []);
      await _monter(tester, const FideleHomeScreen(), api);
      expect(find.text('CHAÎNE DE PRIÈRE'), findsNothing);
      expect(find.text('Chaîne de prière'), findsOneWidget);
      expect(find.text('Activités'), findsOneWidget);
      expect(find.text('Aucune activité'), findsOneWidget);
      expect(find.text('Aucune activité à venir.'), findsNothing);
      expect(find.text('Aucun culte'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    });

    testWidgets('thème réel différent : surtitre et thème', (tester) async {
      final api = await _apiMembre(tester);
      final aujourdhui = DateTime.now();
      String iso(DateTime d) =>
          '${d.year}-${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';
      await tester.runAsync(
        () => api.creerProgrammeChainePriere(
          theme: 'Intercession pour les familles',
          dateDebut: iso(aujourdhui),
          dateFin: iso(aujourdhui),
          heureDebut: 0,
          heureFin: 24,
          dureeMinutes: 60,
          publie: true,
        ),
      );
      await _monter(tester, const FideleHomeScreen(), api);
      expect(find.text('CHAÎNE DE PRIÈRE'), findsOneWidget);
      expect(find.text('Intercession pour les familles'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    });
  });

  group('Menu fidèle Favoris et Récents', () {
    testWidgets('sections en tête, zéro doublon, étoile bascule', (
      tester,
    ) async {
      final api = await _apiMembre(tester);
      final prefs = PreferencesLocales();
      await prefs.init();
      await prefs.basculerFavoriMenuFidele(PortesMenuFidele.priere);
      for (final porte in [
        PortesMenuFidele.monEglise,
        PortesMenuFidele.parametres,
        PortesMenuFidele.assistant,
        PortesMenuFidele.calendrier,
      ]) {
        await prefs.enregistrerRecentMenuFidele(porte);
      }
      await _monter(tester, const MenuFideleScreen(), api, preferences: prefs);
      expect(find.text('Favoris (1)'), findsOneWidget);
      expect(find.text('Récents (3)'), findsOneWidget);
      // 8 portes, chacune une seule fois.
      for (final titre in [
        'Mon église',
        'Ma cellule',
        'Prière',
        'Témoignages',
        'Calendrier',
        'Offrir l’abonnement',
        'Assistant',
        'Paramètres',
      ]) {
        expect(find.text(titre), findsOneWidget, reason: titre);
      }
      // Groupes restants : Vie 3 (Mon église, Ma cellule,
      // Témoignages), Mon espace 1 (Offrir).
      expect(find.text('Vie de l’église'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('Mon espace'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Retirer Prière des favoris'),
        findsOneWidget,
      );

      // Étoiler Mon église : il passe en Favoris, Récents
      // garde 3 portes, Vie tombe à 2.
      await tester.tap(find.bySemanticsLabel('Ajouter Mon église aux favoris'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Favoris (2)'), findsOneWidget);
      expect(find.text('Récents (3)'), findsOneWidget);
      expect(find.text('Mon église'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);

      // Désétoiler Prière : il revient dans son groupe.
      await tester.tap(find.bySemanticsLabel('Retirer Prière des favoris'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Favoris (1)'), findsOneWidget);
      expect(find.text('Prière'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    });

    testWidgets('sans favori ni récent : groupes seuls, 8 portes', (
      tester,
    ) async {
      final api = await _apiMembre(tester);
      await _monter(tester, const MenuFideleScreen(), api);
      expect(find.textContaining('Favoris'), findsNothing);
      expect(find.textContaining('Récents'), findsNothing);
      expect(find.text('5'), findsOneWidget);
      expect(find.text('Mon église'), findsOneWidget);
      expect(find.text('Paramètres'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    });

    testWidgets('ouvrir une porte l’inscrit en tête des Récents', (
      tester,
    ) async {
      final api = await _apiMembre(tester);
      final prefs = PreferencesLocales();
      await prefs.init();
      await _monter(tester, const MenuFideleScreen(), api, preferences: prefs);
      await tester.tap(find.text('Assistant'));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      expect(prefs.menuRecentsFidele, [PortesMenuFidele.assistant]);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    });
  });
}
