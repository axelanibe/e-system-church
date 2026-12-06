import 'package:esystem_church/config/icones_lucide.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

/// Reproduction du défaut signalé par Axel (6 déc. 2026) : dans un
/// TextField, la loupe IconeLucide en prefixIcon rend géante en
/// direct, alors que la même icône dans un IconButton (suffixIcon)
/// rend petite. Le test mesure les deux rendus.
void main() {
  testWidgets('la loupe prefixIcon rend à 16 px comme la suffixIcon',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TextField(
            decoration: InputDecoration(
              labelText: 'Rechercher dans la Bible',
              // Conteneur fixe 48 px : le préfixe impose une taille
              // minimale de 48 px à son enfant, ce qui gonflait le
              // SVG à 48 px. Le conteneur fixe recentre le SVG à
              // sa taille déclarée de 16 px.
              prefixIcon: const SizedBox(
                width: 48,
                height: 48,
                child: Center(
                  child: IconeLucide(nom: 'search', taille: 16),
                ),
              ),
              suffixIcon: IconButton(
                icon: const IconeLucide(nom: 'search', taille: 16),
                tooltip: 'Rechercher',
                onPressed: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final tailles = tester
        .widgetList<SvgPicture>(find.byType(SvgPicture))
        .map((w) => tester.getSize(find.byWidget(w)))
        .toList();
    // ignore: avoid_print
    print('tailles SvgPicture prefixe puis suffixe : $tailles');
    expect(tailles.length, 2);
    expect(tailles[0].width, 16);
    expect(tailles[0].height, 16);
    expect(tailles[1].width, 16);
    expect(tailles[1].height, 16);
  });
}
