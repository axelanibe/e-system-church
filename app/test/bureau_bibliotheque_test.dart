import 'package:esystem_church/bureau/bureau_app.dart';
import 'package:esystem_church/bureau/bureau_bibliotheque.dart';
import 'package:esystem_church/bureau/bureau_lot4_ecrans.dart';
import 'package:esystem_church/bureau/bureau_projection_modele.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bibliothèque recherche versions recueils', () {
    expect(chercherBibliotheque('ostervald').single.id, 'fra_fob');
    expect(
      chercherBibliotheque('hymnal').single.type,
      BureauTypeBibliotheque.recueil,
    );
    expect(catalogueBibliotheque.length, greaterThanOrEqualTo(6));
  });

  test('moments culte complets', () {
    expect(
      momentsCulte,
      containsAll(<String>[
        'Bienvenue',
        'Louange',
        'Adoration',
        'Prière',
        'Lecture',
        'Prédication',
        'Témoignage',
        'Annonces',
        'Offrande',
        'Sainte Cène',
        'Baptême',
        'Bénédiction',
        'Au revoir',
      ]),
    );
  });

  testWidgets('horloge télévision et fond moment lisible', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: BureauApp.theme,
        home: Scaffold(
          body: BureauRenduDiapo(
            diapo: const BureauDiapo(
              type: BureauDiapoType.annonce,
              titre: 'Bienvenue',
              texte: 'Texte lisible',
            ),
            reglages: const BureauReglagesProjection(moment: 'Louange'),
            eglise: 'Église test',
            heureFixe: DateTime(2026, 12, 18, 9, 41),
            finMinuteurEpochMs:
                DateTime(2026, 12, 18, 9, 43, 30).millisecondsSinceEpoch,
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('horloge-television')), findsOneWidget);
    expect(find.text('09:41 · 2:30'), findsOneWidget);
    expect(find.text('Texte lisible'), findsOneWidget);
  });
}
