import 'package:esystem_church/widgets/ecran_chargement_logo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app({bool animationsReduites = false}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(390, 844),
        disableAnimations: animationsReduites,
      ),
      child: const EcranChargementLogo(),
    ),
  );
}

double _opaciteLogo(WidgetTester tester) {
  final widget = tester.widget<Opacity>(
    find.byKey(const Key('logo-chargement')),
  );
  return widget.opacity;
}

void main() {
  testWidgets('390 px : entrée animée du logo, arcs, puis pulsation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    expect(find.byType(Image), findsOneWidget);
    expect(find.byKey(const Key('arcs-chargement')), findsOneWidget);
    expect(find.text('e-System Church'), findsOneWidget);
    // Début d'entrée : le logo est encore en fondu.
    expect(_opaciteLogo(tester), lessThan(1));

    // Milieu d'entrée : fondu en cours, aucun débordement à 390 px.
    await tester.pump(const Duration(milliseconds: 800));
    expect(_opaciteLogo(tester), greaterThan(0));
    expect(tester.takeException(), isNull);

    // Entrée de 1,6 s terminée : logo plein, nom visible.
    await tester.pump(const Duration(milliseconds: 900));
    expect(_opaciteLogo(tester), 1);
    expect(tester.takeException(), isNull);

    // Pulsation d'attente en boucle : l'échelle bouge entre deux
    // instants, sans erreur.
    double echelle() {
      final transform = tester.widgetList<Transform>(
        find.ancestor(
          of: find.byKey(const Key('logo-chargement')),
          matching: find.byType(Transform),
        ),
      );
      // Parmi les Transform ancêtres (montée, échelle), celui
      // d'échelle a le facteur horizontal le plus grand.
      return transform
          .map((t) => t.transform.storage[0])
          .reduce((a, b) => a > b ? a : b);
    }

    await tester.pump(const Duration(milliseconds: 900));
    final echelle1 = echelle();
    await tester.pump(const Duration(milliseconds: 900));
    final echelle2 = echelle();
    expect(echelle1, isNot(equals(echelle2)));
    expect(tester.takeException(), isNull);
  });

  testWidgets('animations réduites : état final statique, sans boucle', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app(animationsReduites: true));
    // Directement l'état final, logo plein.
    expect(_opaciteLogo(tester), 1);
    expect(find.text('e-System Church'), findsOneWidget);

    // Aucune animation en boucle : tout se stabilise.
    await tester.pumpAndSettle();
    expect(_opaciteLogo(tester), 1);
    expect(tester.takeException(), isNull);
  });
}
