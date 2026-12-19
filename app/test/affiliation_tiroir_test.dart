import 'dart:io';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/register_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _EtatAffiliation extends AppState {
  _EtatAffiliation(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  Church? get church => const Church(
    id: 'eglise-affiliation',
    code: 'ESC-9999',
    name: 'Église Essai',
    city: 'Abidjan',
    commune: 'Abidjan',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );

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

Future<void> _pomperInscription(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(
          value: _EtatAffiliation(FauxApiService()),
        ),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        home: const RegisterScreen(),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  setUpAll(_chargerPolices);

  testWidgets('affiliation champ compact, tiroir bas 390', (tester) async {
    await _pomperInscription(tester);

    // Champ compact seul, aucune pastille, sélection visible.
    expect(find.byKey(const Key('champ_affiliation')), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.text('Ministère ou réseau'), findsOneWidget);
    expect(find.text('Je ne sais pas'), findsOneWidget);
    expect(find.text('Église indépendante'), findsNothing);
    expect(tester.takeException(), isNull);

    // Toucher ouvre le tiroir bas, trois choix.
    await tester.tap(find.byKey(const Key('champ_affiliation')));
    await tester.pumpAndSettle();
    expect(
      find.text('Votre église fait partie d’un ministère ou d’un réseau ?'),
      findsOneWidget,
    );
    expect(find.text('Église indépendante'), findsOneWidget);
    expect(find.text('Annexe'), findsOneWidget);
    expect(find.text('Je ne sais pas'), findsWidgets);
    expect(tester.takeException(), isNull);

    // Choix, fermeture automatique, sélection visible au champ.
    await tester.tap(find.byKey(const Key('affiliation_choix_independante')));
    await tester.pumpAndSettle();
    expect(
      find.text('Votre église fait partie d’un ministère ou d’un réseau ?'),
      findsNothing,
    );
    expect(find.text('Église indépendante'), findsOneWidget);
    expect(find.text('Annexe'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
