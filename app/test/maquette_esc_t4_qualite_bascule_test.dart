import 'faux_api_service.dart';
import 'faux_donnees.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/parametres.dart';
import 'package:esystem_church/screens/qualite_bascule_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Tranche T4, maquette admin ESC — Qualité et bascule (migration 047).
/// La bascule n’avait jamais été créée : écran avec la version de
/// l’application et de l’API, contrôles qualité en données réelles,
/// choix du canal de version enregistré en base.
/// Données EXEMPLE uniquement, jamais de données réelles.
class _EtatFaux extends AppState {
  _EtatFaux(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  Church? get church => DemoSeed().plateau;

  @override
  bool get isAdmin => true;
}

Future<FauxApiService> _connecter(WidgetTester tester) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(
        identifiant: DemoAccounts.adminEmail, password: 'demo1234'),
  );
  tester.view.physicalSize = const Size(390, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  return api;
}

Future<void> _pomper(
  WidgetTester tester,
  Widget ecran,
  FauxApiService api,
) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(
          value: _EtatFaux(api),
        ),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(home: Scaffold(body: ecran)),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  group('Canal de version', () {
    test('parse beta, défaut stable quand le champ est absent', () {
      const beta = EgliseParametres(canalVersion: 'beta');
      expect(beta.canalVersion, 'beta');
      final sansCanal = EgliseParametres.fromJson(const {
        'eglise_nom': 'Église EXEMPLE',
      });
      expect(sansCanal.canalVersion, 'stable');
      final lu = EgliseParametres.fromJson(const {
        'canal_version': 'beta',
      });
      expect(lu.canalVersion, 'beta');
    });

    test('FauxApiService : le canal survit à un aller-retour', () async {
      final api = FauxApiService();
      await api.login(
        identifiant: DemoAccounts.adminEmail,
        password: 'demo1234',
      );
      expect((await api.getParametres()).canalVersion, 'stable');
      final maj = await api.saveParametres(canalVersion: 'beta');
      expect(maj.canalVersion, 'beta');
      expect((await api.getParametres()).canalVersion, 'beta');
      final retour = await api.saveParametres(canalVersion: 'stable');
      expect(retour.canalVersion, 'stable');
    });

    test('FauxApiService : /sante simulée avec version', () async {
      final api = FauxApiService();
      final sante = await api.getSante();
      expect(sante['status'], 'ok');
      expect(sante['version'], '0.1.0');
    });
  });

  group('Écran Qualité et bascule', () {
    testWidgets('versions et contrôles avec les données simulées',
        (tester) async {
      final api = await _connecter(tester);
      await _pomper(tester, const QualiteBasculeScreen(), api);
      // Version de l’application (AppConfig) et de l’API (faux
      // /sante) : toutes deux 0.1.0 en démo.
      expect(find.text('0.1.0'), findsNWidgets(2));
      expect(find.text('API'), findsOneWidget);
      // Contrôles en données réelles du faux : aucune sauvegarde,
      // 2FA non activée, Wave configuré (une clé enregistrée).
      expect(find.text('Aucune sauvegarde.'), findsOneWidget);
      expect(find.text('Non activée pour ce compte.'), findsOneWidget);
      expect(find.text('1 compte configuré sur 3.'), findsOneWidget);
      expect(find.text('Stable'), findsOneWidget);
      expect(find.text('Bêta'), findsOneWidget);
      // La bascule ne promet pas de build bêta aujourd’hui.
      expect(
        find.textContaining('un seul build est diffusé'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('choix Bêta puis enregistrement', (tester) async {
      final api = await _connecter(tester);
      await _pomper(tester, const QualiteBasculeScreen(), api);
      await tester.tap(find.text('Bêta'));
      await tester.pump();
      await tester.tap(find.text('Enregistrer le canal'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.text('Canal Bêta enregistré pour l’église.'),
        findsOneWidget,
      );
      // Lecture hors zone fictive : le faux attend 120 ms réelles.
      final parametres =
          await tester.runAsync(() => api.getParametres());
      expect(parametres?.canalVersion, 'beta');
      expect(tester.takeException(), isNull);
    });
  });
}
