import 'dart:convert';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/bienvenue_adresse.dart';
import 'package:esystem_church/screens/carte_eglises_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _Etat extends AppState {
  _Etat(this._api);
  final ApiService _api;
  @override
  ApiService get api => _api;
  @override
  String? get role => 'membre';
}

class _TuilesTest extends TileProvider {
  static final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
  );

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(_png);
}

class _TuilesErreur extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(Uint8List.fromList([0, 1, 2, 3]));
}

AnnuaireEglisesCarte _annuaire() => AnnuaireEglisesCarte(
  rayonUtiliseKm: 10,
  eglises: [
    EgliseCarte(
      id: 'eglise-carte-1',
      code: 'ESC-0001',
      nom: 'Temple Exemple',
      ministereNom: 'Ministère Exemple',
      ville: 'Bingerville',
      pays: 'Côte d’Ivoire',
      adresse: 'Rue du Temple',
      latitude: 5.355,
      longitude: -3.889,
      visibilite: 'exact',
      distanceMetres: 1200,
      propreEglise: true,
      memeMinistere: true,
      bienvenueActive: true,
      telephone: '+2250700000000',
      whatsappLien:
          'https://api.whatsapp.com/send?phone=2250700000000&text=Bonjour',
      prochainCulteTitre: 'Culte du dimanche',
      prochainCulteAt: DateTime(2026, 12, 27, 9),
    ),
    const EgliseCarte(
      id: 'eglise-carte-2',
      code: 'ESC-0002',
      nom: 'Temple Voisin',
      ville: 'Abidjan',
      pays: 'Côte d’Ivoire',
      latitude: 5.3599,
      longitude: -4.0083,
      distanceMetres: 8500,
      bienvenueActive: true,
    ),
  ],
);

Future<FauxApiService> _ouvrir(
  WidgetTester tester, {
  ModeCarteEglises mode = ModeCarteEglises.carte,
  FournisseurPositionCarte? position,
  TileProvider? tuiles,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final api = FauxApiService();
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: _Etat(api),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        home: CarteEglisesScreen(
          annuaireInitial: _annuaire(),
          modeInitial: mode,
          fournisseurPosition: position,
          fournisseurTuiles: tuiles ?? _TuilesTest(),
        ),
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  return api;
}

void main() {
  testWidgets('390 carte réelle, attribution, bascule et Localise-moi', (
    tester,
  ) async {
    await _ouvrir(tester);
    expect(find.text('Églises près de moi'), findsOneWidget);
    expect(find.text('Carte'), findsOneWidget);
    expect(find.text('Liste'), findsOneWidget);
    expect(find.text('Localise-moi'), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    expect(find.byType(FlutterMap), findsOneWidget);
    final carte = tester.widget<FlutterMap>(find.byType(FlutterMap));
    expect(carte.options.backgroundGridOptions, isNull);
    await expectLater(
      find.byType(CarteEglisesScreen),
      matchesGoldenFile('goldens/carte_eglises_carte_390.png'),
    );
  });

  test('fournisseur tuiles production, cache et identification', () {
    expect(
      CarteEglisesScreen.urlTuilesDefaut,
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    );
    expect(CarteEglisesScreen.userAgentTuiles, contains('e-System-Church'));
    expect(
      CarteEglisesScreen.userAgentTuiles,
      contains('e-system@connexionprophetique.com'),
    );
    expect(CarteEglisesScreen.cacheTuilesMaxOctets, 100000000);
    expect(CarteEglisesScreen.cacheTuilesFraicheur, const Duration(days: 7));
    final annuaire = AnnuaireEglisesCarte.fromJson({
      'fournisseur_carte': {
        'nom': 'Fournisseur test',
        'url_tuiles': 'https://tuiles.exemple.test/{z}/{x}/{y}.png',
        'attribution': '© Fournisseur test',
        'attribution_url': 'https://exemple.test/attribution',
      },
    });
    expect(annuaire.fournisseurCarte.nom, 'Fournisseur test');
    expect(
      annuaire.fournisseurCarte.urlTuiles,
      'https://tuiles.exemple.test/{z}/{x}/{y}.png',
    );
    final invalide = AnnuaireEglisesCarte.fromJson({
      'fournisseur_carte': {
        'url_tuiles': 'http://tuiles.exemple.test/{z}/{x}/{y}.png',
      },
    });
    expect(
      invalide.fournisseurCarte.urlTuiles,
      CarteEglisesScreen.urlTuilesDefaut,
    );
  });

  testWidgets('tuiles hors ligne, erreur visible, reprise et liste', (
    tester,
  ) async {
    await _ouvrir(tester, tuiles: _TuilesErreur());
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Fond carte indisponible'), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);

    await tester.tap(find.text('Réessayer'));
    await tester.pump();
    expect(find.text('Chargement carte'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Fond carte indisponible'), findsOneWidget);

    await tester.tap(find.text('Liste'));
    await tester.pumpAndSettle();
    expect(find.text('Temple Exemple'), findsOneWidget);
    expect(find.text('Fond carte indisponible'), findsNothing);
  });

  testWidgets('fournisseur production natif sans plantage en-têtes', (
    tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => '/tmp/e-system-carte-test-cache',
        );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _Etat(FauxApiService()),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.theme,
          home: CarteEglisesScreen(annuaireInitial: _annuaire()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(find.text('Églises près de moi'), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
  });

  testWidgets('390 liste, recherche, fiche et actions réelles', (tester) async {
    final api = await _ouvrir(tester, mode: ModeCarteEglises.liste);
    expect(find.text('Temple Exemple'), findsOneWidget);
    expect(find.text('Temple Voisin'), findsOneWidget);
    expect(find.text('Mon église'), findsOneWidget);
    await expectLater(
      find.byType(CarteEglisesScreen),
      matchesGoldenFile('goldens/carte_eglises_liste_390.png'),
    );

    await tester.enterText(find.byType(TextField), 'Voisin');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Temple Exemple'), findsNothing);
    expect(find.text('Temple Voisin'), findsOneWidget);

    await tester.tap(find.text('Temple Voisin'));
    await tester.pumpAndSettle();
    expect(find.text('Itinéraire'), findsOneWidget);
    expect(find.text('Appeler'), findsOneWidget);
    expect(find.text('WhatsApp'), findsOneWidget);
    expect(find.text('Je visite'), findsOneWidget);
    expect(
      find.text('Contact public non consenti par cette église.'),
      findsOneWidget,
    );
    final qr = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Carte QR temporaire'),
    );
    expect(qr.onPressed, isNull);

    await tester.tap(find.text('Je visite'));
    await tester.pumpAndSettle();
    expect(api.derniereVisiteCarte, 'eglise-carte-2');
    expect(find.text('Visite prévue'), findsWidgets);
    await tester.tap(find.text('Carte QR temporaire'));
    await tester.pumpAndSettle();
    expect(find.text('Bienvenue dans la maison du Seigneur.'), findsOneWidget);
    expect(
      find.text('QR temporaire · renouvelé toutes les 30 secondes'),
      findsOneWidget,
    );
  });

  testWidgets('Localise-moi touche seulement, géofence Bienvenue', (
    tester,
  ) async {
    var appelsPosition = 0;
    final api = await _ouvrir(
      tester,
      position: () async {
        appelsPosition++;
        return const PositionCarteEglises(5.355, -3.889, 8);
      },
    );
    expect(appelsPosition, 0);
    await tester.tap(find.text('Localise-moi'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(appelsPosition, 1);
    expect(api.derniereEntreeBienvenue, 'eglise-carte-1');
    expect(find.text('Bienvenue dans la maison du Seigneur.'), findsOneWidget);
    await tester.tap(find.text('Carte QR'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Temple Exemple'), findsOneWidget);
  });
}
