import 'package:esystem_church/screens/register_fidele_screen.dart';
import 'package:esystem_church/screens/register_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _EtatFaux extends AppState {
  _EtatFaux(this._api);
  final ApiService _api;
  @override
  ApiService get api => _api;
}

Future<void> _pomper(WidgetTester tester, Widget ecran) async {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('flutter_secure_storage'),
        (call) async => null,
      );
  addTearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter_secure_storage'),
          null,
        ),
  );
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(
          value: _EtatFaux(FauxApiService()),
        ),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(home: ecran),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('fidèle, nom ou code, ministère puis temple, même bouton', (
    tester,
  ) async {
    await _pomper(tester, const RegisterFideleScreen());
    expect(find.text('Nom ou code'), findsWidgets);
    expect(find.text('Continuer'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Méthodiste');
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    // Ministère touché, même champ recherche le temple.
    await tester.tap(find.text('Grâce Divine — Plateau'));
    await tester.pumpAndSettle();
    expect(find.text('Temple'), findsOneWidget);
    expect(find.text('Nom du temple'), findsOneWidget);
    expect(find.text('Continuer'), findsOneWidget);
  });

  testWidgets('annexe, code ou ministère en haut, temple seulement', (
    tester,
  ) async {
    await _pomper(tester, const RegisterScreen());
    expect(find.text('Code ou ministère'), findsWidgets);
    expect(find.text('Nom du temple'), findsOneWidget);
    expect(find.text('Code de tutelle, facultatif'), findsNothing);
  });
}
