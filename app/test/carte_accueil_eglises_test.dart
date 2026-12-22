import 'dart:convert';
import 'dart:io';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/bienvenue_adresse.dart';
import 'package:esystem_church/screens/carte_eglises_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/carte_accueil_eglises.dart';
import 'package:flutter/material.dart';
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
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    // Capture locale fond réel si tuile fournie, CI repli uni.
    const chemin = String.fromEnvironment('CARTE_TUILE_TEST');
    if (chemin.isNotEmpty && File(chemin).existsSync()) {
      return MemoryImage(File(chemin).readAsBytesSync());
    }
    return MemoryImage(_png);
  }
}

EgliseCarte _eglise(int i) => EgliseCarte(
  id: 'eglise-accueil-$i',
  code: 'ESC-000$i',
  nom: 'Temple $i',
  ville: i == 1 ? 'Bingerville' : 'Abidjan',
  latitude: 5.355 + i * 0.004,
  longitude: -3.889 - i * 0.004,
  distanceMetres: i * 1200,
  visibilite: 'exact',
);

Future<FauxApiService> _ouvrir(
  WidgetTester tester, {
  Size taille = const Size(390, 844),
  AnnuaireEglisesCarte? annuaire,
  bool public = false,
  FournisseurPositionCarte? position,
  VoidCallback? onOuvrir,
}) async {
  tester.view.physicalSize = taille;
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
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              const Text('Activités'),
              CarteAccueilEglises(
                public: public,
                annuaireInitial: annuaire,
                fournisseurPosition: position,
                fournisseurTuiles: _TuilesTest(),
                onOuvrirCarte: onOuvrir,
              ),
              const Text('Quiz biblique'),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 800)),
  );
  await tester.pump(const Duration(milliseconds: 300));
  return api;
}

void main() {
  testWidgets('390 après activités avant Quiz, trois maximum', (tester) async {
    var ouvertures = 0;
    await _ouvrir(
      tester,
      annuaire: AnnuaireEglisesCarte(
        eglises: [_eglise(1), _eglise(2), _eglise(3), _eglise(4)],
      ),
      onOuvrir: () => ouvertures++,
    );
    expect(find.text('Églises près de moi'), findsOneWidget);
    expect(find.text('Temple 1'), findsOneWidget);
    expect(find.text('Temple 3'), findsOneWidget);
    expect(find.text('Temple 4'), findsNothing);
    expect(find.text('Localise-moi'), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    final yActivites = tester.getTopLeft(find.text('Activités')).dy;
    final yCarte = tester.getTopLeft(find.text('Églises près de moi')).dy;
    final yQuiz = tester.getTopLeft(find.text('Quiz biblique')).dy;
    expect(yActivites < yCarte && yCarte < yQuiz, isTrue);
    await expectLater(
      find.byType(CarteAccueilEglises),
      matchesGoldenFile('goldens/carte_accueil_eglises_390.png'),
    );
    await tester.tap(find.text('Temple 2'));
    await tester.pump();
    expect(ouvertures, 1);
  });

  testWidgets('tablette carte compacte plus haute', (tester) async {
    await _ouvrir(
      tester,
      taille: const Size(834, 1112),
      annuaire: AnnuaireEglisesCarte(eglises: [_eglise(1), _eglise(2)]),
    );
    expect(find.byType(FlutterMap), findsOneWidget);
    await expectLater(
      find.byType(CarteAccueilEglises),
      matchesGoldenFile('goldens/carte_accueil_eglises_tablette.png'),
    );
  });

  testWidgets('masquée sans église consentie', (tester) async {
    await _ouvrir(
      tester,
      annuaire: const AnnuaireEglisesCarte(eglises: []),
    );
    expect(find.text('Églises près de moi'), findsNothing);
    expect(find.text('Localise-moi'), findsNothing);
    expect(find.byType(FlutterMap), findsNothing);
  });

  testWidgets('Localise-moi toucher seulement, public transmis', (
    tester,
  ) async {
    var appels = 0;
    final api = await _ouvrir(
      tester,
      public: true,
      position: () async {
        appels++;
        return const PositionCarteEglises(5.355, -3.889, 8);
      },
    );
    expect(appels, 0);
    expect(api.dernierAnnuaireCartePublic, isTrue);
    expect(find.text('Temple Exemple'), findsOneWidget);
    await tester.tap(find.text('Localise-moi'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(appels, 1);
    expect(api.dernierAnnuaireCartePublic, isTrue);
  });
}
