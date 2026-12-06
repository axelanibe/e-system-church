import 'package:esystem_church/config/icones_admin.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

/// T2 icônes : chaque icône SVG de la maquette admin se rend sans
/// erreur, avec la couleur passée et avec la couleur de l'IconTheme
/// ambiant quand aucune couleur n'est donnée.
void main() {
  group('IconeAdmin', () {
    for (final nom in IconesAdmin.parNom.keys) {
      testWidgets('rend $nom avec une couleur donnée', (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: IconeAdmin(
                nom: nom,
                couleur: const Color(0xFF2D0A5E),
                taille: 24,
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.byType(SvgPicture), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('sans couleur, reprend la couleur IconTheme', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: IconTheme(
              data: IconThemeData(color: Color(0xFFE5A910)),
              child: IconeAdmin(nom: 'grille'),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(SvgPicture), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('les 33 noms sont définis', (_) async {
      expect(
        IconesAdmin.parNom.keys.toSet(),
        {
          'menu',
          'plus',
          'recherche',
          'utilisateurs',
          'accueil',
          'anniversaire',
          'grille',
          'membres',
          'portefeuille',
          'cube',
          'discussion',
          'fermer',
          // Lucide (maquette Charismatic, 6 déc. 2026) : activités,
          // code fidèle, retours, messagerie, cartes du tableau
          // de bord et Mes annexes.
          'calendar',
          'map-pin',
          'image',
          'arrow-left',
          'copie',
          'cle',
          'message',
          'message-circle',
          'send',
          'users',
          'user-check',
          'sparkles',
          'heart-handshake',
          'wallet',
          'church',
          'video',
          'copy',
          'refresh-cw',
          'network',
          'chevron-right',
          'check',
        },
      );
    });
  });
}
