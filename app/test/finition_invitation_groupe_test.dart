import 'package:esystem_church/screens/invitation_groupe_screen.dart';
import 'package:esystem_church/screens/register_fidele_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

class _EtatFaux extends AppState {
  _EtatFaux(this._api);
  final ApiService _api;
  @override
  ApiService get api => _api;
}

void main() {
  testWidgets('invitation département, lien serveur et inscription seule 390px', (tester) async {
    final api = FauxApiService();
    await tester.runAsync(() => api.login(identifiant: DemoAccounts.adminEmail, password: 'demo1234'));
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    Widget app(Widget home) => ChangeNotifierProvider<AppState>.value(
          value: _EtatFaux(api),
          child: MaterialApp(home: home),
        );
    await tester.pumpWidget(app(const InvitationGroupeScreen(
        typeGroupe: 'departement', nomGroupe: 'Jeunesse', groupeId: 'dep-1')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Jeunesse'), findsOneWidget);
    expect(find.textContaining('/i/ESC-G-'), findsOneWidget);
    expect(find.text('Copier le lien'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final inv = await tester.runAsync(() => api.creerInvitationGroupe(
        typeGroupe: 'cellule', nomGroupe: 'Cellule Cocody', groupeId: 'cel-1'));
    await tester.pumpWidget(app(RegisterFideleScreen(invitationCode: inv!['code'] as String)));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Cellule Cocody'), findsOneWidget);
    expect(find.text('Code de l’église'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
