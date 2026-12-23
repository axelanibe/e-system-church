import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/bienvenue_adresse.dart';
import 'package:esystem_church/screens/reglage_bienvenue_adresse_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/state/app_state.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _TuilesTest extends TileProvider {
  static final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
  );
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(_png);
}

class _EtatAdmin extends AppState {
  _EtatAdmin(this._api);
  final ApiService _api;
  @override
  ApiService get api => _api;
  @override
  bool get isAdmin => true;
  @override
  String? get role => 'admin_eglise';
}

ReglageBienvenueAdresse _reglage({
  bool whatsapp = false,
  String visibilite = 'masque',
}) => ReglageBienvenueAdresse(
  egliseNom: 'Église Exemple',
  estTutelle: true,
  bienvenueActive: true,
  adresse: 'Rue des Jardins Plateau',
  ville: 'Abidjan',
  latitude: 5.355,
  longitude: -3.889,
  adresseSource: 'localise_moi',
  adressePrecisionMetres: 8,
  adressePrecisionGpsMetres: 8,
  geocodageConfigure: true,
  visibilite: visibilite,
  whatsappNumero: whatsapp ? '2250704141414' : null,
  whatsappConsentement: whatsapp,
  whatsappLien: whatsapp
      ? 'https://api.whatsapp.com/send?phone=2250704141414&text=Bonjour'
      : null,
  qualite: const QualiteAdresse(
    score: 75,
    niveau: 'moyenne',
    raisons: ['Adresse renseignée', 'Épingle Localise-moi'],
  ),
);

Future<FauxApiService> _ouvrir(
  WidgetTester tester, {
  ReglageBienvenueAdresse? reglage,
  FournisseurPositionBienvenue? position,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final api = FauxApiService();
  api.reglageBienvenuePourTest = reglage ?? _reglage();
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: _EtatAdmin(api),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        home: ReglageBienvenueAdresseScreen(
          reglageInitial: reglage ?? _reglage(),
          fournisseurPosition: position,
          fournisseurTuiles: _TuilesTest(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return api;
}

void main() {
  testWidgets('390 copie maquette, ordre et libellés', (tester) async {
    await _ouvrir(tester);
    expect(find.text('Réglage Bienvenue'), findsOneWidget);
    expect(
      find.text('Mère, tutelle, autonome. Mêmes fonctions.'),
      findsOneWidget,
    );
    expect(find.text('Bienvenue QR'), findsOneWidget);
    expect(find.text('Adresse de l’église'), findsOneWidget);
    expect(find.text('Localise-moi'), findsOneWidget);
    expect(find.text('Touchez la cible pour vous localiser.'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Rayon de détection'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('150'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Annuaire Églises près de moi'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Masqué'), findsOneWidget);
    expect(find.text('Approximatif'), findsOneWidget);
    expect(find.text('Exact vérifié'), findsOneWidget);
    expect(find.text('Invisible dans l’annuaire.'), findsOneWidget);
    expect(find.text('Aperçu WhatsApp'), findsNothing);
  });

  testWidgets('Localise-moi trouvé précision, recentrage', (tester) async {
    await _ouvrir(
      tester,
      position: () async => const PositionBienvenue(5.36, -3.9, 8),
    );
    await tester.tap(find.text('Localise-moi'));
    await tester.pumpAndSettle();
    expect(find.text('Position trouvée · précision 8 m'), findsOneWidget);
    expect(find.text('5.360000'), findsOneWidget);
  });

  testWidgets('Localise-moi imprécis, correction demandée', (tester) async {
    await _ouvrir(
      tester,
      position: () async => const PositionBienvenue(5.36, -3.9, 85),
    );
    await tester.tap(find.text('Localise-moi'));
    await tester.pumpAndSettle();
    expect(
      find.text('Position imprécise · précision 85 m. Corrigez l’épingle.'),
      findsOneWidget,
    );
  });

  testWidgets('consentement exact demandé, WhatsApp consenti aperçu', (
    tester,
  ) async {
    final api = await _ouvrir(tester, reglage: _reglage(whatsapp: true));
    await tester.scrollUntilVisible(
      find.text('Exact vérifié'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Exact vérifié'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Exact vérifié'));
    await tester.pumpAndSettle();
    expect(find.text('Exact demandé, vérification en cours.'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Aperçu WhatsApp'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.textContaining('api.whatsapp.com/send?phone=225'),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.text('Enregistrer'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(api.dernierEnregistrementBienvenue?['visibilite'], 'exact');
    expect(api.dernierEnregistrementBienvenue?['whatsapp_consentement'], true);
  });

  testWidgets('suggestions adresse, choix, épingle confirmée', (tester) async {
    final api = await _ouvrir(tester);
    await tester.enterText(
      find.widgetWithText(TextField, 'Adresse, quartier ou repère'),
      'pres du marche',
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(api.derniereRequeteAdresse, 'pres du marche');
    expect(find.text('Marché de Bingerville'), findsOneWidget);
    expect(find.textContaining('Exact'), findsOneWidget);
    await tester.tap(find.text('Marché de Bingerville'));
    await tester.pumpAndSettle();
    expect(find.text('5.355000'), findsOneWidget);
    expect(find.text('Confirmer cet emplacement'), findsOneWidget);
    await tester.ensureVisible(find.text('Confirmer cet emplacement'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmer cet emplacement'));
    await tester.pumpAndSettle();
    expect(find.text('Épingle confirmée'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Enregistrer'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(
      api.dernierEnregistrementBienvenue?['adresse_source'],
      'google_places',
    );
    expect(
      api.dernierEnregistrementBienvenue?['adresse_place_id'],
      'place-test-123456',
    );
    expect(api.dernierEnregistrementBienvenue?['epingle_confirmee'], true);
    expect(
      api.dernierEnregistrementBienvenue?['adresse_precision_gps_metres'],
      isNull,
    );
  });

  testWidgets('import lien aperçu rien publié, doublon neutre', (tester) async {
    await _ouvrir(tester);
    await tester.scrollUntilVisible(
      find.text('Importer le lien'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Coller le lien de la fiche'),
      'https://www.google.com/maps/@5.355,-3.889,17z',
    );
    await tester.ensureVisible(find.text('Importer le lien'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Importer le lien'));
    await tester.pumpAndSettle();
    expect(find.text('Aperçu import · source Google Maps'), findsOneWidget);
    expect(find.text('Confirmer'), findsOneWidget);
    expect(find.text('Corriger l’épingle'), findsOneWidget);
  });
}
