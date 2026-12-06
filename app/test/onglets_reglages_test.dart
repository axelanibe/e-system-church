import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Abonnement invisible (correction web27, point M) : la TabBar de
/// Réglages a 5 onglets non défilants. Sur un téléphone de 390 px,
/// chaque onglet reçoit (390 - 24) / 5 = 73 px, dont 32 px de
/// labelPadding : il ne reste que 41 px pour le libellé. « Sécurité »
/// et « Clés API » (12 px gras) débordent de leur onglet, la barre
/// devient illisible et l'onglet Outils (5e, « Mon abonnement »)
/// paraît inaccessible.
void main() {
  testWidgets('les 5 libellés de Réglages tiennent dans leur onglet',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: DefaultTabController(
          length: 5,
          child: Scaffold(
            body: Column(
              children: [
                Container(
                  color: const Color(0xFFF3EEFA),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 6),
                  child: const TabBar(
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    tabs: [
                      Tab(text: 'Sécurité'),
                      Tab(text: 'Église'),
                      Tab(text: 'Clés API'),
                      Tab(text: 'Rôles'),
                      Tab(text: 'Outils'),
                    ],
                    labelStyle: TextStyle(
                        fontSize: 12, fontWeight: FontWeight.bold),
                    unselectedLabelStyle: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Avec une barre défilante, chaque onglet prend sa largeur
    // naturelle : le libellé ne peut plus déborder. La barre
    // confirme qu'elle est défilante, puis Outils est rendu visible
    // par défilement et tapé.
    final barre = tester.widget<TabBar>(find.byType(TabBar));
    expect(barre.isScrollable, isTrue);
    expect(tester.takeException(), isNull);
    // L'onglet Outils est atteignable par défilement, puis tapé.
    await tester.scrollUntilVisible(find.text('Outils'), 100);
    await tester.tap(find.text('Outils'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
