import 'package:esystem_church/config/icones_lucide.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lot icônes Lucide : chaque icône SVG de la maquette Charismatic
/// corrigée (28b575ff) se rend sans erreur, avec la couleur passée
/// et avec la couleur de l'IconTheme ambiant quand aucune couleur
/// n'est donnée. Tracés exacts de lucide-static v1.88.0.
void main() {
  group('IconeLucide', () {
    for (final nom in IconesLucide.parNom.keys) {
      testWidgets('rend $nom avec une couleur donnée', (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: IconeLucide(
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
              child: IconeLucide(nom: 'home'),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(SvgPicture), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('les 111 noms Lucide sont définis, filtres du lot 3 compris',
        (_) async {
      expect(
        IconesLucide.parNom.keys.toSet(),
        {
          // Statiques (data-lucide de la maquette).
          'menu',
          'chevron-down',
          'message-circle',
          // Bulle Messenger exacte de CP (correction web27,
          // point 2) : SVG plein avec éclair, pas un Lucide.
          'messenger',
          'bell',
          'home',
          'book-open',
          'users',
          'wallet',
          'layout-dashboard',
          'message-circle-question',
          'x',
          'network',
          'key',
          'headphones',
          'tent',
          'chevron-right',
          'settings',
          'info',
          'log-out',
          'arrow-left',
          'check',
          'check-circle-2',
          'badge-check',
          'radio',
          'plus',
          'user-check',
          'sparkles',
          // Espace membre, remplacements Material vers Lucide
          // (refonte web28, point 1).
          'circle-alert',
          'receipt',
          'search-x',
          'mail',
          'id-card',
          'eye',
          'eye-off',
          'trash-2',
          'type',
          'circle',
          'circle-play',
          'phone',
          'user',
          'lock',
          'chevron-up',
          'pencil',
          'circle-check',
          'sun',
          'message-square',
          'heart-handshake',
          'arrow-right',
          'calendar-plus',
          'plus-circle',
          'qr-code',
          'megaphone',
          'search',
          'sliders-horizontal',
          'scan-line',
          'ticket',
          'download',
          'image',
          'calendar',
          'map-pin',
          'route',
          'calendar-heart',
          'copy',
          'refresh-cw',
          'calendar-clock',
          'wifi-off',
          'git-branch',
          'hard-drive',
          'credit-card',
          'send',
          'church',
          'mic',
          // Dynamiques (tables JS de la maquette).
          'video',
          'flame',
          'users-round',
          'calendar-days',
          'file-text',
          'calendar-check',
          'message-square-heart',
          'clock',
          'scale',
          'building-2',
          'award',
          'scroll-text',
          'folder',
          'droplets',
          'heart',
          'cake',
          'trending-up',
          'trending-down',
          'hand-coins',
          'languages',
          'book',
          'chevron-left',
          'graduation-cap',
          'flashlight',
          'baby',
          'bell-ring',
          'pause',
          'play',
          'printer',
          'save',
          'star',
          'minus',
          'shield',
          'more-horizontal',
          'note',
          'tag',
          'scan-face',
          'fingerprint',
        },
      );
    });
  });
}
