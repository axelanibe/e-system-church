import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/screens/login_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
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
  testWidgets('Connexion maquette 390, carte haut bouton flux', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(value: _Etat(FauxApiService())),
          ChangeNotifierProvider<PreferencesLocales>.value(
            value: PreferencesLocales(),
          ),
        ],
        child: MaterialApp(theme: AppTheme.theme, home: const LoginScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Connexion'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Retour'), findsOneWidget);
    expect(find.text('Connexion'), findsOneWidget);
    expect(find.text('Courriel ou +225 07 00 00 00 00'), findsOneWidget);
    expect(find.byIcon(Icons.visibility), findsNothing);
    expect(find.byIcon(Icons.visibility_off), findsNothing);

    final premierChamp = tester.getRect(find.byType(TextFormField).first);
    expect(premierChamp.left, 30);
    expect(premierChamp.width, 330);
    expect(premierChamp.top, lessThan(130));

    final bouton = tester.getRect(
      find.widgetWithText(FilledButton, 'Se connecter'),
    );
    expect(bouton.left, 14);
    expect(bouton.width, 362);
    expect(bouton.height, 54);
    expect(bouton.top, lessThan(420));

    final oublie = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Mot de passe oublié'),
    );
    expect(
      oublie.style?.foregroundColor?.resolve(<WidgetState>{}),
      PaletteEsc.bleu,
    );
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(LoginScreen),
      matchesGoldenFile('goldens/tranche_connexion_390.png'),
    );
  });
}
