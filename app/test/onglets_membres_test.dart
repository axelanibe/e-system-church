import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Reproduction du décalage signalé par Axel (6 déc. 2026) : la
/// rangée d'onglets Membres est décalée à droite, le premier onglet
/// « Liste » ne s'aligne pas avec le bord du contenu (16 px).
void main() {
  testWidgets('le premier onglet Liste s’aligne sur 16 px',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DefaultTabController(
          length: 6,
          child: Scaffold(
            body: Column(
              children: [
                Container(
                  color: const Color(0xFFF3EEFA),
                  padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
                  child: TabBar(
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicator: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  dividerColor: Colors.transparent,
                  labelColor: const Color(0xFF2D0A5E),
                  labelStyle: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                  unselectedLabelColor:
                      const Color(0xFF2D0A5E).withValues(alpha: 0.6),
                  unselectedLabelStyle: const TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: 12.5,
                  ),
                  tabs: const [
                    Tab(text: 'Liste'),
                    Tab(text: 'Fiche'),
                    Tab(text: 'Familles'),
                    Tab(text: 'Cellules'),
                    Tab(text: 'Anniversaires'),
                    Tab(text: 'Check-in Enfants'),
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
    final liste = tester.getTopLeft(find.text('Liste'));
    // ignore: avoid_print
    print('position Liste : $liste');
    // Le texte « Liste » doit commencer près du bord du contenu
    // (16 px), pas décalé à droite.
    expect(liste.dx, closeTo(32, 1));
  });
}
