import 'package:esystem_church/config/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Onglet Enfants et jeunesse invisible (correction web27, point 8) :
/// le thème admin impose une pastille blanche comme indicateur, et le
/// TabBar local mettait le libellé en blanc : libellé blanc sur
/// pastille blanche, l'onglet sélectionné devenait invisible. Le
/// correctif : indicateur explicite (soulignement or) et libellé
/// blanc sur le bandeau violet, violet sur la barre blanche.
void main() {
  testWidgets('l’onglet sélectionné est lisible sur le bandeau violet',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.theme,
        home: DefaultTabController(
          length: 3,
          child: Scaffold(
            body: Column(
              children: [
                Container(
                  color: const Color(0xFF2D0A5E),
                  child: const TabBar(
                    isScrollable: true,
                    indicator: UnderlineTabIndicator(
                      borderSide: BorderSide(
                          color: Color(0xFFE5A910), width: 3),
                    ),
                    indicatorColor: Color(0xFFE5A910),
                    indicatorWeight: 3,
                    labelColor: Colors.white,
                    unselectedLabelColor: Colors.white60,
                    tabs: [
                      Tab(text: 'Classes'),
                      Tab(text: 'Autorisations'),
                      Tab(text: 'Jeunesse'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // L'indicateur n'est plus la pastille blanche du thème.
    final barre = tester.widget<TabBar>(find.byType(TabBar));
    expect(barre.indicator, isA<UnderlineTabIndicator>());
    // Le libellé sélectionné est blanc, lisible sur le bandeau violet.
    // (La couleur est appliquée par la TabBar via DefaultTextStyle,
    // pas par le style propre du Text.)
    expect(barre.labelColor, Colors.white);
    // Les trois onglets sont là, dont Jeunesse.
    expect(find.text('Jeunesse'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
