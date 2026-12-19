import 'package:esystem_church/screens/pare_feu_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('blocage pare-feu, choix maquette 390', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: PareFeuBlocageScreen(
          payload: {},
          pareFeu: {
            'niveau': 'exact',
            'signaux': ['nom_exact'],
            'ministere': {
              'id': '00000000-0000-0000-0000-000000000001',
              'nom': 'Église Exemple',
              'ville': 'Abidjan',
              'pays': 'Côte d’Ivoire',
            },
          },
        ),
      ),
    );
    expect(find.text('Ce nom existe déjà'), findsOneWidget);
    expect(find.text('Nous sommes une annexe'), findsOneWidget);
    expect(find.text('Église différente, même nom'), findsOneWidget);
    expect(find.text('Modifier le nom'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Nous sommes une annexe'));
    await tester.pump();
    expect(find.text('Demande de rattachement'), findsOneWidget);
    expect(find.text('Envoyer la demande'), findsOneWidget);
  });

  testWidgets('refus et acceptation réutilisables', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              PareFeuRefus(motif: 'Preuves insuffisantes.'),
              PareFeuAcceptation(annexe: true, compteur: '52 ensemble'),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Demande refusée'), findsOneWidget);
    expect(find.text('Annexe rattachée'), findsOneWidget);
  });
}
