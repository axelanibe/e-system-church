import 'package:esystem_church/widgets/bouton_messagerie_entete.dart';
import 'package:esystem_church/widgets/en_tete_clair.dart';
import 'package:esystem_church/widgets/logo_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// T3 en-tête : bouton Messagerie en en-tête de la coquille admin,
/// pastille or cachée à zéro, visible avec le nombre sinon, toucher
/// qui appelle onPressed ; et paramètre `actions` d'EnTeteClair,
/// rendu quand il est renseigné, inchangé quand il est absent.
void main() {
  group('BoutonMessagerieEnTete', () {
    testWidgets('pastille cachée à zéro', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BoutonMessagerieEnTete(
              nonLus: 0,
              onPressed: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('0'), findsNothing);
      expect(find.byTooltip('Messagerie'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('pastille visible avec le nombre à 3', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BoutonMessagerieEnTete(
              nonLus: 3,
              onPressed: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('toucher appelle onPressed', (tester) async {
      var appeles = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BoutonMessagerieEnTete(
              nonLus: 1,
              onPressed: () => appeles++,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byTooltip('Messagerie'));
      expect(appeles, 1);
      expect(tester.takeException(), isNull);
    });
  });

  group('EnTeteClair actions', () {
    testWidgets('l’action se rend', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: EnTeteClair(
              titre: 'Accueil administrateur',
              actions: [
                IconButton(
                  onPressed: null,
                  icon: Icon(Icons.chat_bubble_outline),
                  tooltip: 'Messagerie',
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Accueil administrateur'), findsOneWidget);
      expect(find.byTooltip('Messagerie'), findsOneWidget);
      expect(find.byType(LogoApp), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sans action, le rendu est inchangé', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: EnTeteClair(titre: 'Accueil administrateur'),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Accueil administrateur'), findsOneWidget);
      expect(find.byType(LogoApp), findsOneWidget);
      expect(find.byType(IconButton), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
