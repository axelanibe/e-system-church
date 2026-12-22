import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/cultes.dart';
import 'package:esystem_church/screens/diffuser_annonce_dialog.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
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
    id: 'eglise-test',
    code: 'ESC-0001',
    codeFidele: 'ESC-F-0001',
    name: 'Ministère Test',
    nomTemple: 'Temple Test',
    city: 'Cocody',
    commune: 'Cocody',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );
  @override
  AppUser? get user => const AppUser(
    id: 'utilisateur-test',
    fullName: 'Awa Koné',
    email: 'awa@test.ci',
  );
  @override
  bool get isAdmin => true;
  @override
  bool get isMembre => false;
  @override
  bool get canManageMembers => true;
  @override
  String? get role => 'admin_eglise';
}

void main() {
  test('ancien mélange activité jamais vrai culte', () {
    Culte c(String? type) => Culte(
      id: 'x',
      titre: 'Test',
      dateHeure: '2027-01-03 09:00',
      typeLibelle: type,
    );
    expect(estVraiCulte(c('Culte de dimanche')), isTrue);
    expect(estVraiCulte(c('Veillée de prière')), isTrue);
    expect(estVraiCulte(c(null)), isTrue);
    for (final type in typesActivitePublier) {
      expect(estVraiCulte(c(type)), isFalse, reason: type);
    }
  });

  testWidgets('Publier trois chemins distincts', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = FauxApiService();
    await tester.runAsync(
      () => api.login(
        identifiant: DemoAccounts.adminEmail,
        password: DemoAccounts.password,
      ),
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(value: _Etat(api)),
          ChangeNotifierProvider<PreferencesLocales>.value(
            value: PreferencesLocales(),
          ),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.theme,
          locale: const Locale('fr'),
          supportedLocales: const [Locale('fr')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const PublierScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    await expectLater(
      find.byType(PublierScreen),
      matchesGoldenFile('goldens/publier_chemins_390.png'),
    );
    tester.view.physicalSize = const Size(390, 1600);
    await tester.pump(const Duration(milliseconds: 300));
    // Culte, champs culte seulement.
    expect(find.text('Culte'), findsOneWidget);
    expect(find.text('Activité'), findsOneWidget);
    expect(find.text('Annonce'), findsOneWidget);
    expect(find.text('Culte de dimanche'), findsOneWidget);
    expect(find.text('Thème'), findsOneWidget);
    expect(find.text('Orateur'), findsOneWidget);
    expect(find.text('Description'), findsNothing);

    // Activité, champs activité seulement, aucun champ culte.
    await tester.tap(find.text('Activité'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Description'), findsOneWidget);
    expect(find.text('Responsable'), findsOneWidget);
    expect(find.text('Thème'), findsNothing);
    expect(find.text('Orateur'), findsNothing);
    expect(find.text('Programmation'), findsNothing);
    expect(find.text('Heure de fin'), findsNothing);

    // Création activité, destination activités, jamais cultes.
    final avantCultes = (await tester.runAsync(() => api.getCultes()))!.length;
    await tester.enterText(
      find.byType(TextField).first,
      'Sortie jeunesse test',
    );
    await tester.ensureVisible(find.text('Date'));
    await tester.pump(const Duration(milliseconds: 300));
    final datePos = tester.getTopLeft(find.text('Date'));
    await tester.tapAt(datePos + const Offset(60, 48));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('OK'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tapAt(const Offset(195, 1540));
    await tester.pump(const Duration(seconds: 2));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 1)),
    );
    await tester.pump(const Duration(milliseconds: 300));
    final activites = await tester.runAsync(() => api.getActivites());
    expect(
      activites!.any((a) => a.titre == 'Sortie jeunesse test' && a.publiee),
      isTrue,
    );
    final apresCultes = (await tester.runAsync(() => api.getCultes()))!.length;
    expect(apresCultes, avantCultes);
  });
}
