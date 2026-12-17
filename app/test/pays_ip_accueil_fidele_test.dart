import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/fidele.dart';
import 'package:esystem_church/screens/fidele_home_screen.dart';
import 'package:esystem_church/screens/liste_notifications_screen.dart';
import 'package:esystem_church/screens/login_plateforme_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/services/verset_du_jour.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    id: 'eglise-exemple',
    code: 'ESC-0001',
    name: 'Église EXEMPLE',
    city: 'Ville EXEMPLE',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );

  @override
  AppUser? get user => const AppUser(
    id: 'membre-exemple',
    fullName: 'Membre EXEMPLE',
    email: 'membre@example.ci',
  );

  @override
  bool get isMembre => true;

  @override
  String? get role => 'membre';
}

class _ApiNotifications extends FauxApiService {
  @override
  Future<int> getAnnoncesNonLues() async => 2;

  @override
  Future<List<NotificationFidele>> getMesNotifications() async => [
    const NotificationFidele(id: 'n1', titre: 'Non lue', message: 'Réelle'),
    NotificationFidele(
      id: 'n2',
      titre: 'Lue',
      message: 'Réelle',
      lueAt: DateTime(2026, 12, 16),
    ),
    NotificationFidele(
      id: 'n3',
      titre: 'Future',
      message: 'Rappel',
      envoyerLe: DateTime.now().add(const Duration(days: 1)),
    ),
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  final valeurs = <String, String>{};

  setUp(() {
    valeurs.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, (appel) async {
          final args = appel.arguments as Map?;
          final cle = args?['key'] as String?;
          return switch (appel.method) {
            'read' => valeurs[cle],
            'write' => () {
              valeurs[cle!] = args!['value'] as String;
              return null;
            }(),
            'delete' => () {
              valeurs.remove(cle);
              return null;
            }(),
            _ => null,
          };
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, null);
  });

  group('Pays, ordre validé', () {
    test('manuel, IP, locale, dernier, repli', () {
      expect(
        resoudrePaysConnexion(
          manuel: 'FR',
          ip: 'CA',
          locale: 'CI',
          dernier: 'BE',
        ),
        (iso: 'FR', source: SourcePaysConnexion.manuel),
      );
      expect(resoudrePaysConnexion(ip: 'CA', locale: 'FR', dernier: 'CI'), (
        iso: 'CA',
        source: SourcePaysConnexion.ip,
      ));
      expect(resoudrePaysConnexion(locale: 'FR', dernier: 'CA'), (
        iso: 'FR',
        source: SourcePaysConnexion.detecte,
      ));
      expect(resoudrePaysConnexion(dernier: 'CA'), (
        iso: 'CA',
        source: SourcePaysConnexion.dernier,
      ));
      expect(resoudrePaysConnexion(ip: 'XX', locale: 'ZZ').iso, 'CI');
      expect(paysConnuConnexion('ca'), 'CA');
    });

    test('contrôleur, IP Canada puis manuel prioritaire', () async {
      valeurs['esc_connexion_pays_dernier'] = 'CI';
      final controleur = ControleurPaysConnexion(
        recupererPaysIp: () async => 'CA',
        localeIso: 'FR',
      );
      await controleur.charger();
      expect(controleur.iso, 'CA');
      expect(controleur.source, SourcePaysConnexion.ip);
      expect(controleur.pays.indicatif, '+1');

      await controleur.choisir('FR');
      final relu = ControleurPaysConnexion(
        recupererPaysIp: () async => 'CA',
        localeIso: 'CI',
      );
      await relu.charger();
      expect(relu.iso, 'FR');
      expect(relu.source, SourcePaysConnexion.manuel);
      expect(relu.paysIp, 'CA');
      controleur.dispose();
      relu.dispose();
    });
  });

  test('verset, nom court et référence courte', () {
    const verset = VersetDuJour(
      code: 'PSA',
      chapitre: 23,
      verset: 1,
      livre: 'Psaumes',
      texte: 'Texte EXEMPLE',
    );
    expect(verset.reference, 'Psaume 23:1');
    expect(nomsCourtsLivresBible.length, 66);
    expect(nomsCourtsLivresBible['JHN'], 'Jean');
  });

  test('cloche, non lues réelles seulement', () async {
    final etat = _Etat(_ApiNotifications());
    final elements = await chargerNotifications(etat);
    expect(compteurNotifications(elements), 3);
    expect(elements.map((e) => e.titre), [
      'Annonces non lues',
      'Non lue',
      'Lue',
    ]);
  });

  testWidgets('accueil, chaîne datée, verset, activités vides masquées', (
    tester,
  ) async {
    final api = FauxApiService();
    await tester.runAsync(
      () => api.login(
        identifiant: DemoAccounts.membreEmail,
        password: 'demo1234',
      ),
    );
    api.definirActivites(const []);
    final aujourdHui = DateTime.now();
    String iso(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    await tester.runAsync(
      () => api.creerProgrammeChainePriere(
        theme: 'Thème EXEMPLE très long qui reste sur une seule ligne',
        but: 'But EXEMPLE très long qui reste sur une seule ligne aussi',
        dateDebut: iso(aujourdHui),
        dateFin: iso(aujourdHui),
        heureDebut: 0,
        heureFin: 24,
        dureeMinutes: 60,
        publie: true,
      ),
    );
    tester.view.physicalSize = const Size(390, 1600);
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
        ],
        child: MaterialApp(
          theme: AppTheme.theme,
          home: const Scaffold(body: FideleHomeScreen()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(seconds: 3));

    expect(find.text('0 h à 24 h'), findsOneWidget);
    expect(find.textContaining('libres'), findsWidgets);
    final theme = tester.widget<Text>(
      find.text('Thème EXEMPLE très long qui reste sur une seule ligne'),
    );
    expect(theme.maxLines, 1);
    // Verset du jour chargé depuis les assets réels :
    // alterner temps réel et pompes jusqu'à son arrivée.
    for (var i = 0; i < 10; i++) {
      if (find.text('Louis Segond 1910').evaluate().isNotEmpty) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Louis Segond 1910'), findsOneWidget);
    expect(find.textContaining(', Louis Segond 1910'), findsNothing);
    expect(find.text('Activités'), findsNothing);
    expect(find.text('Aucune activité'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
  });
}
