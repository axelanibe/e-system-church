import 'package:esystem_church/screens/register_fidele_screen.dart';
import 'package:esystem_church/screens/register_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _Etat extends AppState {
  _Etat(this._api);
  final ApiService _api;
  @override
  ApiService get api => _api;
}

void main() {
  testWidgets('ESC-T transmis en navigation vers inscription annexe', (
    tester,
  ) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>(
        create: (_) => _Etat(FauxApiService()),
        child: const MaterialApp(home: RegisterFideleScreen()),
      ),
    );
    expect(find.text('Nom ou code'), findsWidgets);
    await tester.enterText(find.byType(TextField).first, 'ESC-T-AB12CD');
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grâce Divine — Plateau'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grâce Divine — Plateau').last);
    await tester.pumpAndSettle();
    expect(find.byType(RegisterScreen), findsOneWidget);
    expect(find.text('Nouvelle annexe'), findsOneWidget);
    expect(find.text('Rattachement'), findsOneWidget);
  });

  testWidgets('RegisterScreen préremplit code tutelle transmis', (
    tester,
  ) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>(
        create: (_) => _Etat(FauxApiService()),
        child: const MaterialApp(
          home: RegisterScreen(codeTutelleInitial: 'ESC-T-XY99ZZ'),
        ),
      ),
    );
    expect(find.text('Nouvelle annexe'), findsOneWidget);
    expect(find.text('Rattachement'), findsOneWidget);
  });
}
