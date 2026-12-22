import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/maquette/menu_maquette.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/calendrier_annuel_screen.dart';
import 'package:esystem_church/screens/menu_fidele_screen.dart';
import 'package:esystem_church/screens/parametres_fidele_screen.dart';
import 'package:esystem_church/screens/patrimoine_screen.dart';
import 'package:esystem_church/screens/prieres_screen.dart';
import 'package:esystem_church/screens/reunions_conseil_screen.dart';
import 'package:esystem_church/screens/settings_screen.dart';
import 'package:esystem_church/screens/temoignages_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/services/verrouillage_securite.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Intérieurs groupe C, 390 par 844.
/// Chiffres, recherche et filtres avant listes, trois points,
/// Qui gère compact, doublons retirés. Données EXEMPLE seulement.
class _Etat extends AppState {
  _Etat(this._api, {required this.admin});

  final ApiService _api;
  final bool admin;

  @override
  ApiService get api => _api;

  @override
  Church? get church => const Church(
    id: 'eglise-test',
    code: 'ESC-0001',
    codeFidele: 'ESC-F-0001',
    name: 'Ministère Grâce Divine',
    nomTemple: 'Temple Shalom',
    city: 'Cocody',
    commune: 'Cocody',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );

  @override
  AppUser? get user =>
      const AppUser(id: 'u-test', fullName: 'Awa Koné', email: 'awa@test.ci');

  @override
  bool get isAdmin => admin;

  @override
  bool get isMembre => !admin;

  @override
  bool get canManageMembers => admin;

  @override
  String? get role => admin ? 'admin_eglise' : 'membre';

  bool deconnecte = false;

  @override
  Future<void> logout() async {
    deconnecte = true;
    notifyListeners();
  }
}

Future<_Etat> _etat(WidgetTester tester, {bool admin = true}) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(
      identifiant: admin ? DemoAccounts.adminEmail : DemoAccounts.membreEmail,
      password: DemoAccounts.password,
    ),
  );
  return _Etat(api, admin: admin);
}

Future<void> _pomper(WidgetTester tester, Widget ecran, _Etat etat) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: etat),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
        ChangeNotifierProvider<VerrouillageSecurite?>.value(
          value: VerrouillageSecurite(),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        home: ecran,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _golden(WidgetTester tester, String nom) async {
  expect(tester.takeException(), isNull, reason: nom);
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/groupe_c_$nom.png'),
  );
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('Patrimoine chiffres recherche filtres trois points', (
    tester,
  ) async {
    final etat = await _etat(tester);
    await _pomper(tester, const PatrimoineScreen(), etat);
    expect(find.textContaining('Biens ·'), findsOneWidget);
    expect(find.text('Valeur'), findsNothing);
    expect(find.text('Qui gère'), findsOneWidget);
    expect(find.text('Équipement'), findsOneWidget);
    expect(find.text('Salles et réservations'), findsOneWidget);
    expect(find.byTooltip('Enregistrer'), findsNothing);
    expect(find.byTooltip('Imprimer'), findsNothing);
    expect(find.text('Supprimer'), findsNothing);
    await _golden(tester, 'patrimoine_390');
  });

  testWidgets('Témoignages deux onglets Enregistrer Demandes', (tester) async {
    final etat = await _etat(tester);
    await _pomper(tester, const TemoignagesScreen(), etat);
    expect(find.text('Enregistrer'), findsWidgets);
    expect(find.text('Demandes'), findsOneWidget);
    expect(find.text('Photo'), findsOneWidget);
    expect(find.text('Vidéo'), findsOneWidget);
    expect(find.text('Audio'), findsOneWidget);
    await _golden(tester, 'temoignages_enregistrer_390');

    final etat2 = await _etat(tester);
    await _pomper(tester, const TemoignagesScreen(), etat2);
    await tester.tap(find.text('Demandes'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Qui gère'), findsOneWidget);
    expect(find.textContaining('Validation'), findsWidgets);
    await _golden(tester, 'temoignages_demandes_390');
  });

  testWidgets('Conseil titre unique chiffres recherche', (tester) async {
    final etat = await _etat(tester);
    await _pomper(tester, const ReunionsConseilScreen(), etat);
    expect(find.text('Conseil'), findsOneWidget);
    expect(find.text('Conseil et décisions'), findsNothing);
    expect(find.textContaining('Réunions ·'), findsOneWidget);
    expect(find.text('En attente'), findsNothing);
    expect(find.text('Qui gère'), findsOneWidget);
    expect(find.text('Supprimer'), findsNothing);
    await _golden(tester, 'conseil_390');
  });

  testWidgets('Calendrier recherche filtres cumulables chiffres', (
    tester,
  ) async {
    final etat = await _etat(tester, admin: false);
    await _pomper(tester, const CalendrierAnnuelScreen(), etat);
    expect(find.text('Mois'), findsOneWidget);
    expect(find.text('Type'), findsOneWidget);
    expect(find.text('Année'), findsOneWidget);
    expect(find.text('Ce mois'), findsNothing);
    await _golden(tester, 'calendrier_390');
  });

  testWidgets('Prière Demandes Chaîne, messages hors onglets', (tester) async {
    final etat = await _etat(tester);
    await _pomper(tester, const PrieresScreen(), etat);
    expect(find.text('Demandes'), findsWidgets);
    expect(find.text('Chaîne'), findsOneWidget);
    expect(find.text('Messages internes'), findsNothing);
    expect(find.text('Nouvelles'), findsWidgets);
    expect(find.text('Heures libres'), findsOneWidget);
    expect(find.text('Qui gère'), findsOneWidget);
    expect(find.text('Supprimer'), findsNothing);
    await _golden(tester, 'priere_demandes_390');
  });

  testWidgets('Menu église rôle réel codes étiquetés badges chiffres', (
    tester,
  ) async {
    final etat = await _etat(tester);
    await _pomper(tester, const Scaffold(body: MaquetteMenu()), etat);
    expect(find.text('Pasteur Principal'), findsNothing);
    expect(find.text('Admin d’église'), findsOneWidget);
    expect(find.textContaining('Tutelle ESC'), findsOneWidget);
    expect(find.textContaining('Fidèle ESC'), findsOneWidget);
    expect(find.text('Mon église'), findsWidgets);
    await _golden(tester, 'menu_eglise_390');
  });

  testWidgets('Menu fidèle une seule porte Prière', (tester) async {
    final etat = await _etat(tester, admin: false);
    await _pomper(tester, const Scaffold(body: MenuFideleScreen()), etat);
    expect(find.text('Prière'), findsOneWidget);
    expect(find.text('Chaîne de prière'), findsNothing);
    await _golden(tester, 'menu_fidele_390');
  });

  testWidgets('Paramètres fidèle titre unique six entrées', (tester) async {
    final etat = await _etat(tester, admin: false);
    await _pomper(tester, const ParametresFideleScreen(), etat);
    expect(find.text('Paramètres'), findsOneWidget);
    expect(find.text('Verrouillage de sécurité'), findsOneWidget);
    expect(find.text('Double authentification'), findsOneWidget);
    expect(find.text('Compte personnel'), findsOneWidget);
    expect(find.text('Supprimer mon compte'), findsOneWidget);
    expect(
      find.text('Votre compte seulement, église conservée'),
      findsOneWidget,
    );
    expect(find.text('Église entière'), findsNothing);
    await _golden(tester, 'parametres_fidele_390');
  });

  testWidgets('Paramètres admin six entrées', (tester) async {
    final etat = await _etat(tester);
    await _pomper(tester, const SettingsScreen(), etat);
    expect(find.text('Paramètres'), findsOneWidget);
    expect(find.text('Double authentification'), findsOneWidget);
    expect(find.text('Se déconnecter'), findsOneWidget);
    expect(find.text('Église entière'), findsOneWidget);
    expect(find.text('Désactiver ou supprimer l’église'), findsOneWidget);
    expect(find.text('Toute l’église, grâce 30 jours'), findsOneWidget);
    expect(find.text('Compte personnel'), findsOneWidget);
    expect(find.text('Supprimer mon compte'), findsOneWidget);
    expect(
      find.text('Votre compte seulement, église conservée'),
      findsOneWidget,
    );
    await tester.tap(find.text('Se déconnecter'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(etat.deconnecte, isTrue);
    await _golden(tester, 'parametres_admin_390');
  });
}
