import 'faux_api_service.dart';
import 'faux_donnees.dart';
import 'package:esystem_church/models/bible.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/finances.dart';
import 'package:esystem_church/screens/enseignements_audio_screen.dart';
import 'package:esystem_church/screens/finances_screen.dart';
import 'package:esystem_church/screens/registres_sycebnl_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Disposition groupe A validée par Axel. Bible sans en-tête,
/// registre SYCEBNL compact avec responsable, Finances sans
/// doublons, Enseignements compteurs une seule fois.
/// Données EXEMPLE uniquement.
class _EtatFaux extends AppState {
  _EtatFaux(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  bool get isAdmin => true;

  @override
  bool get canManageMembers => true;

  @override
  bool get canReadFinances => true;

  @override
  bool get canManageFinances => true;

  @override
  Church? get church => const Church(
    id: 'eglise-ci',
    code: 'ESC-CI',
    name: 'Église Exemple',
    city: 'Abidjan',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );
}

class _ApiGroupeA extends FauxApiService {
  @override
  Future<Rapprochement> getRapprochement({int? annee, int? mois}) async =>
      const Rapprochement(
        annee: 2026,
        mois: 12,
        periode: '2026-12',
        canaux: [],
        nonVentile: LigneRapprochement(
          canal: 'especes',
          entreesConfirmeesFcfa: 0,
          sortiesPayeesFcfa: 0,
          attenduFcfa: 0,
          caisseEntreesFcfa: 0,
          caisseSortiesFcfa: 0,
          caisseNetFcfa: 0,
          ecartFcfa: 0,
          alerte: false,
        ),
        totaux: TotauxRapprochement(
          entreesConfirmeesFcfa: 0,
          sortiesPayeesFcfa: 0,
          attenduFcfa: 0,
          caisseNetFcfa: 0,
          ecartFcfa: 0,
        ),
      );

  @override
  Future<List<ClotureCaisse>> getCloturesCaisse() async => const [];

  @override
  Future<List<CompteBancaire>> getComptesBancaires() async => const [];
}

Future<FauxApiService> _connecter(WidgetTester tester) async {
  final api = _ApiGroupeA();
  await tester.runAsync(
    () => api.login(identifiant: DemoAccounts.adminEmail, password: 'demo1234'),
  );
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  return api;
}

Future<void> _pomper(
  WidgetTester tester,
  Widget ecran,
  FauxApiService api,
) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: _EtatFaux(api)),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(home: Scaffold(body: ecran)),
    ),
  );
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  group('Bible, nom de livre court', () {
    LivreBible livre(String code, String nom) =>
        LivreBible(code: code, nom: nom, testament: 'nouveau', chapitres: 1);

    test('noms longs Louis Segond raccourcis, entiers à l’écran', () {
      expect(livre('MAT', 'Évangile selon Matthieu').nomCourt, 'Matthieu');
      expect(
        livre('1CO', 'Première épître de Paul aux Corinthiens').nomCourt,
        '1 Corinthiens',
      );
      expect(
        livre('1TH', 'Première épître de Paul aux Thessaloniciens').nomCourt,
        '1 Thessaloniciens',
      );
      expect(livre('SNG', 'Cantique des Cantiques').nomCourt, 'Cantique');
    });

    test('noms déjà courts inchangés, King James comprise', () {
      expect(livre('GEN', 'Genèse').nomCourt, 'Genèse');
      expect(livre('MAT', 'Matthew').nomCourt, 'Matthew');
      expect(livre('1CO', '1 Corinthians').nomCourt, '1 Corinthians');
    });
  });

  testWidgets('Enseignements vide, titre sans compteur, puces une ligne', (
    tester,
  ) async {
    final api = await _connecter(tester);
    await _pomper(tester, const EnseignementsAudioScreen(), api);
    expect(find.text('Enseignements'), findsOneWidget);
    expect(find.text('Enseignements (0)'), findsNothing);
    expect(find.text('Publiés · 0'), findsOneWidget);
    expect(find.text('Aucun enseignement.'), findsOneWidget);
    final defilant = tester.widget<SingleChildScrollView>(
      find.byType(SingleChildScrollView).first,
    );
    expect(defilant.scrollDirection, Axis.horizontal);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Finances Caisse, aucun titre doublé, recherche en haut', (
    tester,
  ) async {
    final api = await _connecter(tester);
    await _pomper(tester, const FinancesScreen(sectionInitiale: 1), api);
    // Onglet Caisse une seule fois, carte chiffres sans titre.
    expect(find.text('Caisse'), findsOneWidget);
    expect(find.text('Solde'), findsOneWidget);
    expect(find.text('Comptes'), findsOneWidget);
    // Recherche juste après les chiffres, avant Qui gère en bas.
    final rechercheY = tester.getTopLeft(find.byType(TextField).first).dy;
    final quiGereY = tester.getTopLeft(find.text('Qui gère')).dy;
    expect(rechercheY, lessThan(quiGereY));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Registres SYCEBNL, vide compact et responsable', (tester) async {
    final api = await _connecter(tester);
    await _pomper(tester, const RegistresSycebnlScreen(), api);
    expect(find.text('Registres SYCEBNL'), findsOneWidget);
    expect(find.text('Aucune immobilisation enregistrée'), findsOneWidget);
    expect(find.text('Nouvelle immobilisation'), findsOneWidget);
    await tester.ensureVisible(find.text('Qui gère'));
    await tester.pumpAndSettle();
    expect(find.text('Qui gère'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
