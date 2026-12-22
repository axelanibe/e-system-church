import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/maquette/filtre_deroulant_maquette.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/confiance.dart';
import 'package:esystem_church/models/rattachement.dart';
import 'package:esystem_church/screens/biens_screen.dart';
import 'package:esystem_church/screens/calendrier_annuel_screen.dart';
import 'package:esystem_church/screens/deux_fa_screen.dart';
import 'package:esystem_church/screens/patrimoine_screen.dart';
import 'package:esystem_church/screens/rattachements_screen.dart';
import 'package:esystem_church/screens/reunions_conseil_screen.dart';
import 'package:esystem_church/screens/sauvegarde_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/services/verrouillage_securite.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/cartes_paiement_section.dart';
import 'package:esystem_church/widgets/common_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Disposition groupe B, 390 par 844.
/// Espace maximisé, doublons retirés, filtres compacts alignés,
/// vides compacts, Qui gère compact. Écritures techniques
/// retirées des paramètres. Données EXEMPLE seulement.
class _Etat extends AppState {
  _Etat(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  Church? get church => const Church(
    id: 'eglise-test',
    code: 'ESC-0001',
    codeFidele: 'ESC-F-0001',
    name: 'Église Exemple',
    city: 'Abidjan',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );

  @override
  AppUser? get user =>
      const AppUser(id: 'u-test', fullName: 'Awa Koné', email: 'awa@test.ci');

  @override
  bool get isAdmin => true;

  @override
  bool get canManageMembers => true;

  @override
  String? get role => 'admin_eglise';
}

/// Carte indisponible, aucun bouton proposé.
class _ApiSansCarte extends FauxApiService {
  @override
  Future<Map<String, dynamic>> getCartesPaiement() async => {
    'prestataire_configure': false,
    'items': const [],
  };
}

Future<_Etat> _etat(WidgetTester tester, {FauxApiService? api}) async {
  final faux = api ?? FauxApiService();
  await tester.runAsync(
    () => faux.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    ),
  );
  return _Etat(faux);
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
    matchesGoldenFile('goldens/disposition_b_$nom.png'),
  );
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  test('tutelle résumé court, grammaire singulier, historique gardé', () {
    const un = Rattachement(
      id: 'r1',
      status: 'en_attente',
      egliseId: 'e1',
      egliseCode: 'ESC-0002',
      egliseNom: 'Église Exemple',
      membres: 1,
      contributions: 1,
      depenses: 0,
      historique: 1,
    );
    expect(
      un.transfertResume,
      '1 membre · 1 contribution · 0 dépense · historique gardé',
    );
    const plusieurs = Rattachement(
      id: 'r2',
      status: 'en_attente',
      egliseId: 'e2',
      egliseCode: 'ESC-0003',
      egliseNom: 'Église Exemple',
      membres: 3,
      contributions: 2,
      depenses: 4,
      historique: 9,
    );
    expect(
      plusieurs.transfertResume,
      '3 membres · 2 contributions · 4 dépenses · historique gardé',
    );
  });

  test('erreurs techniques jamais visibles client', () {
    for (final brut in [
      'PAYMENT_SECRETS_KEY non configurée.',
      'GOOGLE_CLIENT_SECRET absent, OAuth Render.',
      'Prestataire carte non configuré.',
      'Fournisseur non configuré.',
      'Chiffrement des secrets non configuré sur le serveur.',
    ]) {
      expect(messageErreurSimple(brut), 'Indisponible pour le moment.');
    }
  });

  testWidgets('Conseil compteurs dans onglets, Qui gère compact', (
    tester,
  ) async {
    final etat = await _etat(tester);
    await _pomper(tester, const ReunionsConseilScreen(), etat);
    expect(find.text('Conseil'), findsOneWidget);
    expect(find.textContaining('Réunions ·'), findsOneWidget);
    expect(find.textContaining('Décisions ·'), findsOneWidget);
    expect(find.text('En attente'), findsNothing);
    expect(find.byType(QuiGereCompactMaquette), findsOneWidget);
    expect(find.text('Statut'), findsOneWidget);
    expect(find.text('Période'), findsOneWidget);
    await _golden(tester, 'conseil_390');
  });

  testWidgets('Tutelle formulaire aligné, vide compact', (tester) async {
    final etat = await _etat(tester);
    await _pomper(tester, const RattachementsScreen(), etat);
    expect(find.text('Demandes de tutelle'), findsOneWidget);
    expect(find.text('Envoyer la demande'), findsOneWidget);
    expect(find.textContaining('membres,'), findsNothing);
    expect(find.textContaining('lignes d’historique'), findsNothing);
    await _golden(tester, 'tutelle_390');
  });

  testWidgets('Salles filtres alignés, titres doublons retirés', (
    tester,
  ) async {
    final etat = await _etat(tester);
    await _pomper(tester, const BiensScreen(), etat);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Salles et réservations'), findsOneWidget);
    expect(find.textContaining('Salles ·'), findsOneWidget);
    expect(find.textContaining('Matériel ·'), findsOneWidget);
    expect(find.text('Salles'), findsNothing);
    expect(find.text('Statut'), findsOneWidget);
    expect(find.text('Période'), findsOneWidget);
    expect(find.byType(QuiGereCompactMaquette), findsOneWidget);
    await _golden(tester, 'salles_390');
  });

  testWidgets('Patrimoine valeur dans Qui gère, liens compacts', (
    tester,
  ) async {
    final etat = await _etat(tester);
    await _pomper(tester, const PatrimoineScreen(), etat);
    expect(find.textContaining('Biens ·'), findsOneWidget);
    expect(find.textContaining('Maintenance ·'), findsOneWidget);
    expect(find.text('Valeur'), findsNothing);
    expect(find.byType(QuiGereCompactMaquette), findsOneWidget);
    expect(find.text('Équipement'), findsOneWidget);
    expect(find.text('Salles et réservations'), findsOneWidget);
    await _golden(tester, 'patrimoine_390');
  });

  testWidgets('Calendrier trois filtres alignés, Année pas seule', (
    tester,
  ) async {
    final etat = await _etat(tester);
    await _pomper(tester, const CalendrierAnnuelScreen(), etat);
    expect(find.text('Mois'), findsOneWidget);
    expect(find.text('Type'), findsOneWidget);
    expect(find.text('Année'), findsOneWidget);
    expect(find.text('Ce mois'), findsNothing);
    final mois = tester.getTopLeft(find.text('Mois')).dy;
    final type = tester.getTopLeft(find.text('Type')).dy;
    final annee = tester.getTopLeft(find.text('Année')).dy;
    expect(mois, type);
    expect(type, annee);
    await _golden(tester, 'calendrier_390');
  });

  testWidgets('Double authentification état unique, bouton court', (
    tester,
  ) async {
    final etat = await _etat(tester);
    await _pomper(tester, const DeuxFaScreen(), etat);
    expect(find.text('Désactivée'), findsOneWidget);
    expect(find.text('Désactivée.'), findsNothing);
    expect(find.text('Activer'), findsOneWidget);
    await _golden(tester, 'deux_fa_390');
  });

  testWidgets('Carte indisponible, aucun bouton, aucun doublon', (
    tester,
  ) async {
    final etat = await _etat(tester, api: _ApiSansCarte());
    await _pomper(
      tester,
      const Scaffold(body: CartesPaiementSection()),
      etat,
    );
    expect(find.text('Indisponible pour le moment.'), findsOneWidget);
    expect(find.text('Carte enregistrée.'), findsNothing);
    expect(find.text('Ajouter une carte'), findsNothing);
    expect(find.text('Actualiser'), findsNothing);
    expect(find.textContaining('prestataire'), findsNothing);
    await _golden(tester, 'carte_390');
  });

  testWidgets('Sauvegarde Drive indisponible, aucun bouton', (tester) async {
    final api = FauxApiService()
      ..driveStatut = const DriveStatut(
        configure: false,
        connecte: false,
        message: 'GOOGLE_CLIENT_ID OAuth Render',
      );
    final etat = await _etat(tester, api: api);
    await _pomper(tester, const SauvegardeScreen(), etat);
    expect(find.text('Drive plateforme non branché. Sauvegarde locale disponible.'), findsOneWidget);
    expect(find.text('Non branché'), findsOneWidget);
    expect(find.textContaining('GOOGLE_CLIENT'), findsNothing);
    expect(find.text('Connecter mon compte Google'), findsNothing);
    expect(find.text('Créer une sauvegarde locale'), findsOneWidget);
    await _golden(tester, 'sauvegarde_390');
  });
}
