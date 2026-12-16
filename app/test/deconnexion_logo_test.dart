import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/ecran_chargement_logo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'faux_api_service.dart';

AppState _etat(String role, {bool tutelle = false}) {
  final eglise = Church(
    id: 'eglise-test',
    code: 'ESC-TEST',
    name: 'Église Exemple',
    status: 'active',
    nomTemple: 'Temple Exemple',
    parentChurchId: tutelle ? 'eglise-mere-test' : null,
  );
  return AppState.pourTests(
    api: FauxApiService(),
    user: const AppUser(
      id: 'u1',
      fullName: 'Exemple Test',
      email: 'exemple@test.local',
    ),
    church: eglise,
    role: role,
  );
}

void main() {
  testWidgets('déconnexion immédiate, logo court, tous rôles', (tester) async {
    for (final cas in [
      _etat('admin_eglise'),
      _etat('admin_eglise', tutelle: true),
      _etat('membre'),
      _etat('super_admin'),
    ]) {
      expect(cas.isLoggedIn, isTrue);
      final sortie = cas.logout();
      // Session fermée aussitôt, avant la fin du logo animé.
      expect(cas.deconnexionEnCours, isTrue);
      expect(cas.isLoggedIn, isFalse);
      expect(cas.user, isNull);
      expect(cas.church, isNull);
      await tester.pump(const Duration(seconds: 3));
      await sortie;
      expect(cas.deconnexionEnCours, isFalse);
      expect(cas.isLoggedIn, isFalse);
    }
  });

  testWidgets('390 px, logo animé déconnexion, aucun écran vide', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: EcranChargementLogo(),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('e-System Church'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/deconnexion_logo_390.png'),
    );
    // Laisse l'animation se terminer proprement.
    await tester.pumpWidget(const SizedBox());
  });
}
