import 'package:esystem_church/models/corrections.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/correction_erreur.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Lot 8, correction des erreurs par l'église.
/// Motif obligatoire, confirmation de suppression, historique avant
/// après auteur date, Historique réservé à l'admin, largeur 390.
/// Données EXEMPLE uniquement.

class _Etat extends AppState {
  _Etat(this._api, this._role);

  final ApiService _api;
  final String _role;

  @override
  ApiService get api => _api;
  @override
  String? get role => _role;
}

Future<FauxApiService> _pomper(
  WidgetTester tester, {
  String role = 'admin_eglise',
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(
      identifiant: DemoAccounts.adminEmail,
      password: 'demo1234',
    ),
  );
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>(
      create: (_) => _Etat(api, role),
      child: MaterialApp(
        home: Scaffold(
          appBar: AppBar(
            title: const Text('EXEMPLE'),
            actions: [
              PopupMenuButton<String>(
                key: const Key('trois-points'),
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: const Icon(Icons.more_vert),
                itemBuilder: (_) =>
                    itemsCorrectionMenu(admin: role == 'admin_eglise'),
              ),
            ],
          ),
          body: Builder(
            builder: (context) => Column(
              children: [
                FilledButton(
                  onPressed: () => ouvrirCorrectionErreur(
                    context,
                    entite: EntiteCorrection.membre,
                    id: 'membre-exemple',
                    titre: 'Corriger le membre',
                    champs: const [
                      ChampCorrection(
                        cle: 'full_name',
                        label: 'Nom',
                        valeur: 'Nom EXEMPLE',
                      ),
                    ],
                  ),
                  child: const Text('Ouvrir correction'),
                ),
                FilledButton(
                  onPressed: () => ouvrirSuppressionCorrection(
                    context,
                    entite: EntiteCorrection.presence,
                    id: 'presence-exemple',
                    titre: 'Supprimer la présence',
                    message: 'Supprimer cette présence EXEMPLE ?',
                  ),
                  child: const Text('Ouvrir suppression'),
                ),
                FilledButton(
                  onPressed: () => ouvrirHistoriqueCorrection(
                    context,
                    entite: EntiteCorrection.contribution,
                    id: 'contribution-exemple',
                    titre: 'Historique de la contribution',
                  ),
                  child: const Text('Ouvrir historique'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return api;
}

void main() {
  testWidgets('trois points admin : Corriger, Historique, Supprimer, 390 px', (
    tester,
  ) async {
    await _pomper(tester);
    await tester.tap(find.byKey(const Key('trois-points')));
    await tester.pumpAndSettle();
    expect(find.text('Corriger'), findsOneWidget);
    expect(find.text('Historique'), findsOneWidget);
    expect(find.text('Supprimer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('trois points non admin : pas d’Historique', (tester) async {
    await _pomper(tester, role: 'tresorier');
    await tester.tap(find.byKey(const Key('trois-points')));
    await tester.pumpAndSettle();
    expect(find.text('Corriger'), findsOneWidget);
    expect(find.text('Historique'), findsNothing);
    expect(find.text('Supprimer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('corriger : motif obligatoire, bouton bloqué sans motif', (
    tester,
  ) async {
    final api = await _pomper(tester);
    await tester.tap(find.text('Ouvrir correction'));
    await tester.pumpAndSettle();
    final confirmer = tester.widget<FilledButton>(
      find.byKey(const Key('correction-confirmer')),
    );
    expect(confirmer.onPressed, isNull);
    expect(
      tester.getSize(find.byKey(const Key('correction-confirmer'))).height,
      greaterThanOrEqualTo(44),
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Nom'),
      'Nom corrigé EXEMPLE',
    );
    await tester.enterText(
      find.byKey(const Key('correction-motif')),
      'Erreur de saisie EXEMPLE',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('correction-confirmer')));
    await tester.pumpAndSettle();
    expect(api.correctionsRecues, hasLength(1));
    expect(api.correctionsRecues.single['motif'], 'Erreur de saisie EXEMPLE');
    expect(
      (api.correctionsRecues.single['champs'] as Map)['full_name'],
      'Nom corrigé EXEMPLE',
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
  });

  testWidgets('supprimer : motif et confirmation obligatoires', (tester) async {
    final api = await _pomper(tester);
    await tester.tap(find.text('Ouvrir suppression'));
    await tester.pumpAndSettle();
    FilledButton bouton() => tester.widget<FilledButton>(
      find.byKey(const Key('suppression-confirmer')),
    );
    expect(bouton().onPressed, isNull);
    await tester.enterText(
      find.byKey(const Key('suppression-motif')),
      'Pointage en double EXEMPLE',
    );
    await tester.pump();
    expect(bouton().onPressed, isNull);
    await tester.tap(find.byKey(const Key('suppression-confirmation')));
    await tester.pump();
    expect(bouton().onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('suppression-confirmer')));
    await tester.pumpAndSettle();
    expect(api.correctionsRecues, hasLength(1));
    expect(api.correctionsRecues.single['action'], 'supprimer');
    expect(api.correctionsRecues.single['confirmation'], isTrue);
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
  });

  testWidgets('historique : avant, après, motif, auteur, date, 390 px', (
    tester,
  ) async {
    final api = await _pomper(tester);
    api.historiqueCorrections['contribution/contribution-exemple'] = [
      HistoriqueCorrection(
        id: 'audit-exemple',
        action: 'contribution.corrige',
        motif: 'Montant mal saisi EXEMPLE',
        avant: const {'amount_fcfa': 5000},
        apres: const {'amount_fcfa': 15000},
        auteur: 'Admin EXEMPLE',
        date: DateTime(2026, 12, 13, 10, 30),
      ),
    ];
    await tester.tap(find.text('Ouvrir historique'));
    await tester.pumpAndSettle();
    expect(find.text('Correction'), findsOneWidget);
    expect(find.textContaining('Admin EXEMPLE'), findsOneWidget);
    expect(find.textContaining('Motif : Montant mal saisi'), findsOneWidget);
    expect(find.textContaining('avant 5000, après 15000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
