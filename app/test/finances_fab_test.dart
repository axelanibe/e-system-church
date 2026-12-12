import 'faux_api_service.dart';
import 'faux_donnees.dart';
import 'package:esystem_church/screens/finances_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/lot4_esc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// État minimal pour pomper l'écran réel : l'API démo connectée en admin,
/// les droits finances ouverts. Aucun appel réseau, aucune donnée inventée.
class _EtatFaux extends AppState {
  _EtatFaux(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  bool get canReadFinances => true;

  @override
  bool get canManageFinances => true;
}

const _pastilles = [
  'Tous types',
  'Dîmes',
  'Offrandes',
  'Dons',
  'Dépenses',
  'Cotisations',
  'Tous statuts',
  'En attente',
  'Confirmées',
  'Annulées',
];

void main() {
  testWidgets(
      'Finances, Contributions : le plus Ajouter ne masque aucune pastille',
      (tester) async {
    final api = FauxApiService();
    // Temps réel : dans testWidgets l'horloge est fictive, le délai de
    // 120 ms du mock ne se déclencherait jamais sans pompage.
    await tester.runAsync(() => api.login(
          identifiant: DemoAccounts.adminEmail,
          password: DemoAccounts.password,
        ));

    // Corps de l'écran Finances sur le téléphone d'Axel (390 de large,
    // ~580 de haut utile : l'écran est hébergé sous l'en-tête clair de
    // HomeScreen, au-dessus de la barre de navigation. La barre de
    // périmètre, élément de prototype, n'y est plus.)
    tester.view.physicalSize = const Size(390, 580);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      home: ChangeNotifierProvider<AppState>.value(
        value: _EtatFaux(api),
        child: const FinancesScreen(),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Vue d’ensemble'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    final fab = find.byTooltip('Ajouter');
    expect(fab, findsOneWidget);
    const cadre = Rect.fromLTWH(0, 0, 390, 580);

    // Les pastilles vivent dans FiltresPastillesEsc, lot 4. On les
    // cherche là, pour ne pas confondre la pastille Dépenses avec
    // le segment Dépenses, même libellé, autre widget.
    Finder pastille(String libelle) => find.descendant(
          of: find.byType(FiltresPastillesEsc),
          matching: find.text(libelle),
        );

    List<String> masquees() {
      final bouton = tester.getRect(fab);
      final cachees = <String>[];
      for (final libelle in _pastilles) {
        // Sous le pli, la ListView ne construit pas encore la pastille :
        // non visible donc non masquée.
        if (pastille(libelle).evaluate().isEmpty) continue;
        final rect = tester.getRect(pastille(libelle));
        if (rect.overlaps(cadre) && rect.overlaps(bouton)) {
          cachees.add(libelle);
        }
      }
      return cachees;
    }

    void mesurer(String position) {
      final bouton = tester.getRect(fab);
      final lignes = <String>[];
      for (final libelle in _pastilles) {
        if (pastille(libelle).evaluate().isEmpty) {
          lignes.add('$libelle:absent');
          continue;
        }
        final rect = tester.getRect(pastille(libelle));
        lignes.add(
            '$libelle:${rect.top.toStringAsFixed(0)}-${rect.bottom.toStringAsFixed(0)}');
      }
      // ignore: avoid_print
      print('$position bouton=${bouton.top.toStringAsFixed(0)}-'
          '${bouton.bottom.toStringAsFixed(0)} ${lignes.join(' ')} '
          'masquees=${masquees()}');
    }

    // Les pastilles suivent les chiffres de la vue d’ensemble.
    // On descend jusqu’à elles, aucune n’est sous le bouton.
    final scrollVertical = find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    );
    await tester.scrollUntilVisible(
      pastille('Confirmées'),
      300,
      scrollable: scrollVertical.first,
    );
    await tester.pump(const Duration(milliseconds: 300));
    mesurer('depart');
    expect(pastille('Confirmées'), findsOneWidget);
    expect(masquees(), isEmpty);

    // Descente par paliers jusqu'au bout de la liste : à chaque arrêt,
    // aucune pastille visible ne doit être sous le bouton.
    final liste = find.byType(ListView);
    for (var i = 0; i < 10; i++) {
      await tester.drag(liste, const Offset(0, -80));
      await tester.pump(const Duration(milliseconds: 300));
      mesurer('palier${i + 1}');
      expect(masquees(), isEmpty,
          reason: 'pastille masquée au palier ${i + 1}');
    }

    // Retour aux pastilles : visibles, intactes, non masquées.
    await tester.scrollUntilVisible(
      pastille('Confirmées'),
      -300,
      scrollable: scrollVertical.first,
    );
    await tester.pump(const Duration(milliseconds: 300));
    mesurer('retour');
    expect(pastille('Confirmées'), findsOneWidget);
    expect(masquees(), isEmpty);

    // La liste a grandi (grille des 4 chiffres en tête, E-F0) : le
    // retour en haut peut encore animer quand le dernier pompage
    // s'arrête, ce qui laissait un minuteur en attente en fin de test.
    await tester.pumpAndSettle();

    // Le plus de création est en haut à droite, jamais flottant.
    final bouton = tester.getRect(fab);
    expect(bouton.top, lessThan(100));
    expect(masquees(), isEmpty);
  }, timeout: const Timeout(Duration(seconds: 60)));
}
