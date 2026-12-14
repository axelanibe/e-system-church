import 'dart:io';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/rattachement.dart';
import 'package:esystem_church/screens/liste_notifications_screen.dart';
import 'package:esystem_church/screens/register_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/tutelle_identite_esc.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _ApiTutelleCapture extends FauxApiService {
  @override
  Future<RattachementsResult> getRattachements() async =>
      const RattachementsResult(
        recues: [
          Rattachement(
            id: 'demande-capture',
            status: 'en_attente',
            egliseId: 'annexe-capture',
            egliseCode: 'ESC-8888',
            egliseNom: 'Église Annexe Essai',
            egliseVille: 'Bingerville',
            origine: 'inscription',
            membres: 12,
            contributions: 4,
            depenses: 2,
            historique: 9,
          ),
        ],
        emises: [],
      );
}

class _EtatCapture extends AppState {
  _EtatCapture(this._api, {required this.eglise});

  final ApiService _api;
  final Church eglise;

  @override
  ApiService get api => _api;

  @override
  Church? get church => eglise;

  @override
  bool get isAdmin => true;

  @override
  bool get isMembre => false;
}

Future<void> _chargerPolices() async {
  const familles = {
    'Inter': [
      'Inter-Regular.ttf',
      'Inter-Medium.ttf',
      'Inter-SemiBold.ttf',
      'Inter-Bold.ttf',
    ],
    'PlusJakartaSans': [
      'PlusJakartaSans-Regular.ttf',
      'PlusJakartaSans-SemiBold.ttf',
      'PlusJakartaSans-Bold.ttf',
      'PlusJakartaSans-ExtraBold.ttf',
    ],
    'Roboto': ['Inter-Regular.ttf', 'Inter-Bold.ttf'],
    'Georgia': ['Inter-Regular.ttf', 'Inter-Bold.ttf'],
  };
  for (final entree in familles.entries) {
    final chargeur = FontLoader(entree.key);
    for (final fichier in entree.value) {
      final octets = await File('assets/fonts/$fichier').readAsBytes();
      chargeur.addFont(Future.value(ByteData.sublistView(octets)));
    }
    await chargeur.load();
  }
}

Future<void> _pomper(
  WidgetTester tester,
  Widget ecran,
  _EtatCapture etat,
) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: etat),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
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
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  setUpAll(_chargerPolices);

  const autonome = Church(
    id: 'autonome-capture',
    code: 'ESC-9999',
    name: 'Église Annexe Essai',
    city: 'Bingerville',
    commune: 'Bingerville',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );
  const mere = Church(
    id: 'mere-capture',
    code: 'ESC-1234',
    name: 'Église Mère',
    city: 'Abidjan',
    commune: 'Abidjan',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );

  testWidgets('capture inscription tutelle 390', (tester) async {
    final api = _ApiTutelleCapture();
    await _pomper(
      tester,
      const RegisterScreen(),
      _EtatCapture(api, eglise: autonome),
    );
    await tester.tap(find.byType(Radio<bool>).last);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.scrollUntilVisible(
      find.text('Code de tutelle ou code de l’église mère'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/tutelle_inscription_390.png'),
    );
  });

  testWidgets('capture identité demande tutelle 390', (tester) async {
    final api = _ApiTutelleCapture();
    await _pomper(
      tester,
      const Scaffold(
        body: SafeArea(
          child: Padding(
            padding: EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Identité du temple',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                ),
                SizedBox(height: 8),
                TutelleIdentiteEsc(),
              ],
            ),
          ),
        ),
      ),
      _EtatCapture(api, eglise: autonome),
    );
    expect(find.text('Demander la tutelle'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/tutelle_identite_390.png'),
    );
  });

  testWidgets('capture notifications mère tutelle 390', (tester) async {
    final api = _ApiTutelleCapture();
    await _pomper(
      tester,
      const ListeNotificationsScreen(),
      _EtatCapture(api, eglise: mere),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Accepter'), findsOneWidget);
    expect(find.text('Refuser'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/tutelle_notifications_390.png'),
    );
  });
}
