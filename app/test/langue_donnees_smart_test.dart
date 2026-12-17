import 'dart:io';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/us_restantes.dart';
import 'package:esystem_church/screens/langue_donnees_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

/// Langue et données smart, même écran mère tutelle fidèle Plateforme.
/// Sections Langue Affichage Données, Notifications membre seulement,
/// consentements serveur, Ne pas rappeler en switches.
class _ApiConsentements extends FauxApiService {
  int lectures = 0;
  List<String> masquesSauves = [];
  bool? whatsappSauve;
  bool? smsSauve;
  bool? activitesNePasRappelerSauve;

  @override
  Future<MesConsentements> getMesConsentements() async {
    lectures++;
    return const MesConsentements(
      whatsapp: true,
      smsRepli: false,
      evenementsVieMasques: ['anniversaire'],
    );
  }

  @override
  Future<MesConsentements> saveMesConsentements({
    bool? whatsapp,
    bool? smsRepli,
    bool? activitesNePasRappeler,
  }) async {
    whatsappSauve = whatsapp;
    smsSauve = smsRepli;
    activitesNePasRappelerSauve = activitesNePasRappeler;
    return MesConsentements(
      whatsapp: whatsapp ?? false,
      smsRepli: smsRepli ?? false,
      evenementsVieMasques: masquesSauves,
      activitesNePasRappeler: activitesNePasRappeler ?? false,
    );
  }

  @override
  Future<void> masquerEvenementsVie(List<String> types) async {
    masquesSauves = types;
  }
}

class _EtatRole extends AppState {
  _EtatRole(this._api, this.roleFaux);

  final ApiService _api;
  final String roleFaux;

  @override
  ApiService get api => _api;

  @override
  bool get isMembre => roleFaux == 'membre';

  @override
  bool get isAdmin => roleFaux == 'admin_eglise';

  @override
  bool get isSuperAdmin => roleFaux == 'super_admin';
}

Future<void> _pomper(
  WidgetTester tester,
  _ApiConsentements api,
  String role, {
  Size taille = const Size(390, 1400),
}) async {
  tester.view.physicalSize = taille;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: _EtatRole(api, role)),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        home: const LangueDonneesScreen(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, (appel) async => null);
  });

  testWidgets('membre, ordre des sections et unicité des écritures', (
    tester,
  ) async {
    final api = _ApiConsentements();
    await _pomper(tester, api, 'membre');

    const sections = ['Langue', 'Affichage', 'Données', 'Notifications'];
    for (final section in sections) {
      expect(find.text(section), findsOneWidget, reason: section);
    }
    final positions = [
      for (final section in sections) tester.getTopLeft(find.text(section)).dy,
    ];
    expect(positions, orderedEquals([...positions]..sort()));

    // Aperçu taille sans répéter le nom de la taille choisie.
    expect(find.textContaining('Aperçu,'), findsNothing);
    expect(find.text('Normale'), findsOneWidget);
    expect(find.text('Français'), findsOneWidget);
    expect(find.text('Anglais'), findsOneWidget);
    expect(find.text('Mode économique'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('membre, Ne pas rappeler en switches, sauvegarde serveur', (
    tester,
  ) async {
    final api = _ApiConsentements();
    await _pomper(tester, api, 'membre');

    expect(find.byType(Checkbox), findsNothing);
    // Mode économique, WhatsApp, SMS, activités, quatre événements de vie.
    expect(find.byType(Switch), findsNWidgets(8));
    expect(find.text('Ne pas rappeler'), findsOneWidget);
    expect(find.text('Activités'), findsOneWidget);

    await tester.tap(find.text('Activités'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.activitesNePasRappelerSauve, isTrue);

    await tester.tap(find.text('Mariage'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.masquesSauves, containsAll(['anniversaire', 'mariage']));
    expect(api.whatsappSauve, isTrue);
    expect(api.smsSauve, isFalse);
  });

  for (final role in ['admin_eglise', 'super_admin']) {
    testWidgets('$role, aucune notification inventée', (tester) async {
      final api = _ApiConsentements();
      await _pomper(tester, api, role);

      expect(find.text('Langue'), findsOneWidget);
      expect(find.text('Affichage'), findsOneWidget);
      expect(find.text('Données'), findsOneWidget);
      expect(find.text('Notifications'), findsNothing);
      expect(find.text('Ne pas rappeler'), findsNothing);
      expect(find.textContaining('WhatsApp'), findsNothing);
      // Consentements membre jamais lus pour mère tutelle Plateforme.
      expect(api.lectures, 0);
      // Seul switch, le mode économique local.
      expect(find.byType(Switch), findsOneWidget);
    });
  }

  test('Settings église, une seule entrée Langue, celle de Sécurité', () {
    final source = File('lib/screens/settings_screen.dart').readAsStringSync();
    expect('LangueDonneesScreen()'.allMatches(source), hasLength(1));
    expect(source, contains("titre: 'Langue'"));
    expect(source, isNot(contains("titre: 'Langue et données'")));
  });

  testWidgets('capture membre 390 haut', (tester) async {
    await _pomper(
      tester,
      _ApiConsentements(),
      'membre',
      taille: const Size(390, 844),
    );
    await expectLater(
      find.byType(LangueDonneesScreen),
      matchesGoldenFile('goldens/langue_donnees_membre_390.png'),
    );
  });

  testWidgets('capture membre 390 bas notifications', (tester) async {
    await _pomper(
      tester,
      _ApiConsentements(),
      'membre',
      taille: const Size(390, 844),
    );
    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(
      find.byType(LangueDonneesScreen),
      matchesGoldenFile('goldens/langue_donnees_membre_bas_390.png'),
    );
  });

  testWidgets('capture admin église 390', (tester) async {
    await _pomper(
      tester,
      _ApiConsentements(),
      'admin_eglise',
      taille: const Size(390, 844),
    );
    await expectLater(
      find.byType(LangueDonneesScreen),
      matchesGoldenFile('goldens/langue_donnees_admin_390.png'),
    );
  });
}
