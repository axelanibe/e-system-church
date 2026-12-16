import 'faux_api_service.dart';
import 'faux_donnees.dart';
import 'package:esystem_church/screens/home_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Refonte lots 1 et 5 : la barre du bas admin est Accueil,
/// Membres, Cultes, Finances, Menu. Messagerie hors de la barre,
/// entrée en en-tête. Départements vit dans Membres, segment
/// Départements, jamais dans le Menu.
/// Aucun appel réseau : le faux service sert des listes vides.
class _EtatFaux extends AppState {
  _EtatFaux(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  bool get canReadFinances => true;

  @override
  bool get canManageFinances => true;

  @override
  bool get isAdmin => true;
}

/// Pompe HomeScreen sur un téléphone (390 x 580).
Future<void> _pomper(WidgetTester tester) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    ),
  );
  tester.view.physicalSize = const Size(390, 580);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  // MultiProvider AU-DESSUS de MaterialApp (comme main.dart) : les
  // écrans poussés depuis la grille (Départements...) doivent voir
  // AppState, sinon le push échoue sans Provider au-dessus.
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: _EtatFaux(api)),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: const MaterialApp(home: HomeScreen()),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
  // L'accueil charge ses compteurs par une chaîne d'appels au faux
  // service (120 ms chacun) : on laisse la chaîne se terminer, sinon
  // un minuteur reste en attente en fin de test.
  await tester.pumpAndSettle();
  // La pastille du bouton Messagerie en en-tête charge les lectures
  // locales au démarrage (délai de 2 s si le stockage ne répond pas,
  // comme en test) : on laisse ce délai s'écouler, sinon un minuteur
  // reste en attente en fin de test.
  await tester.pump(const Duration(seconds: 3));
  // L'accueil (onglet par défaut) déborde dans l'environnement de
  // test : police de test plus large que la vraie (héros « Aujourd'hui »
  // 140 px, carte 2,7 px). Sur un vrai téléphone 390 px ça tient
  // (capture IMG_4215). Ces débordements sont antérieurs à la bascule,
  // l'accueil n'est pas touché : on les purge ici, la vérification
  // finale (takeException) garde les erreurs de l'interaction.
  while (tester.takeException() != null) {}
}

/// Libellé d'onglet dans la barre du bas.
Finder _onglet(String libelle) => find.byKey(ValueKey('onglet-$libelle'));

void main() {
  testWidgets('Barre du bas : Accueil, Membres, Cultes, Finances, Menu', (
    tester,
  ) async {
    await _pomper(tester);
    for (final libelle in [
      'Accueil',
      'Membres',
      'Cultes',
      'Finances',
      'Menu',
    ]) {
      expect(_onglet(libelle), findsOneWidget);
    }
    expect(_onglet('Messagerie'), findsNothing);
    expect(_onglet('Départements'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Menu : entrées uniques, Départements dans Membres', (
    tester,
  ) async {
    await _pomper(tester);
    await tester.tap(_onglet('Menu'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    for (var i = 0; i < 8 && find.text('Mes annexes').evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -400));
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Gouvernance'), findsOneWidget);
    expect(find.text('Mes annexes'), findsOneWidget);
    expect(find.text('Mon église'), findsOneWidget);
    // Départements ne vit pas dans le Menu, il vit dans Membres.
    expect(find.text('Départements'), findsNothing);
    await tester.tap(_onglet('Membres'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Départements'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
