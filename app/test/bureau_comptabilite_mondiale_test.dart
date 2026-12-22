import 'package:esystem_church/bureau/bureau_comptabilite_mondiale.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'faux_api_service.dart';

/// Comptabilité mondiale bureau, données Exemple seulement.
/// Onglets, boutons réels, états désactivés expliqués, goldens.
Widget _app(FauxApiService api, {bool peutEcrire = true}) {
  return MaterialApp(
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1463D8)),
      scaffoldBackgroundColor: Colors.white,
    ),
    home: Scaffold(
      backgroundColor: Colors.white,
      body: ComptabiliteMondialeDialogue(api: api, peutEcrire: peutEcrire),
    ),
  );
}

Future<void> _taille(WidgetTester tester, Size taille) async {
  tester.view.physicalSize = taille;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('journal 1440, onglets, nouvelle écriture équilibrée', (
    tester,
  ) async {
    await _taille(tester, const Size(1440, 900));
    final api = FauxApiService();
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    expect(find.text('Comptabilité mondiale'), findsOneWidget);
    for (final onglet in [
      'Journal',
      'Balance',
      'Grand livre',
      'Rapprochement',
      'Clôture',
      'Rapports',
    ]) {
      expect(find.text(onglet), findsOneWidget);
    }
    expect(find.textContaining('Reprise contribution dime'), findsOneWidget);
    expect(find.text('Plan installé'), findsOneWidget);
    await expectLater(
      find.byType(ComptabiliteMondialeDialogue),
      matchesGoldenFile('goldens/comptabilite_mondiale_journal_1440.png'),
    );

    await tester.tap(find.text('Nouvelle écriture'));
    await tester.pumpAndSettle();
    expect(find.text('Nouvelle écriture équilibrée'), findsOneWidget);
    final enregistrer = find.widgetWithText(FilledButton, 'Enregistrer');
    expect(tester.widget<FilledButton>(enregistrer).onPressed, isNull);
    await tester.enterText(
      find.widgetWithText(TextField, 'Libellé'),
      'Don Exemple test',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Montant FCFA'),
      '25000',
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Débit 25 000 FCFA'), findsOneWidget);
    expect(tester.widget<FilledButton>(enregistrer).onPressed, isNotNull);
    await tester.tap(enregistrer);
    await tester.pumpAndSettle();
    expect(find.text('Écriture équilibrée enregistrée.'), findsOneWidget);
    expect(find.textContaining('Don Exemple test'), findsOneWidget);
  });

  testWidgets('rapports 1280, bilan équilibré, aucun taux inventé', (
    tester,
  ) async {
    await _taille(tester, const Size(1280, 800));
    await tester.pumpWidget(_app(FauxApiService()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rapports'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Bilan équilibré'), findsOneWidget);
    expect(find.textContaining('Aucun taux de taxe'), findsOneWidget);
    await expectLater(
      find.byType(ComptabiliteMondialeDialogue),
      matchesGoldenFile('goldens/comptabilite_mondiale_rapports_1280.png'),
    );
    await tester.tap(find.text('Balance'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Balance'), findsWidgets);
    expect(find.textContaining('57 Caisse'), findsOneWidget);
  });

  testWidgets('rapprochement suggestion, clôture période', (tester) async {
    await _taille(tester, const Size(1440, 900));
    final api = FauxApiService();
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rapprochement'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Relevé Exemple décembre'), findsOneWidget);
    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Suggestion EC-2026-000002'), findsOneWidget);
    await tester.tap(find.text('Rapprocher'));
    await tester.pumpAndSettle();
    expect(find.text('Ligne rapprochée.'), findsOneWidget);

    await tester.tap(find.text('Clôture'));
    await tester.pumpAndSettle();
    expect(find.textContaining('2026-11 · ouverte'), findsOneWidget);
    await tester.tap(find.text('Clôturer').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Clôture définitive'), findsWidgets);
    await tester.tap(find.text('Clôturer définitivement'));
    await tester.pumpAndSettle();
    expect(find.textContaining('clôturée.'), findsOneWidget);
    expect(api.comptaPeriodesTest.first['statut'], 'cloturee');
  });

  testWidgets('lecture seule, écriture désactivée expliquée', (tester) async {
    await _taille(tester, const Size(1280, 800));
    await tester.pumpWidget(_app(FauxApiService(), peutEcrire: false));
    await tester.pumpAndSettle();
    final bouton = find.widgetWithText(OutlinedButton, 'Reprise ancien');
    expect(tester.widget<OutlinedButton>(bouton).onPressed, isNull);
    expect(
      find.byTooltip(
        'Lecture finances seulement, écriture réservée admin et trésorier.',
      ),
      findsWidgets,
    );
    final nouvelle = find.widgetWithText(FilledButton, 'Nouvelle écriture');
    expect(tester.widget<FilledButton>(nouvelle).onPressed, isNull);
  });

  testWidgets('grand livre choix compte, solde progressif', (tester) async {
    await _taille(tester, const Size(1440, 900));
    await tester.pumpWidget(_app(FauxApiService()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grand livre'));
    await tester.pumpAndSettle();
    expect(find.text('Aucun compte choisi.'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('52 Banque').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Don Exemple décembre'), findsOneWidget);
    expect(find.text('10 000 FCFA'), findsWidgets);
  });
}
