import 'dart:io';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/maquette/bouton_flottant_maquette.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/finances.dart';
import 'package:esystem_church/maquette/cultes_maquette.dart';
import 'package:esystem_church/maquette/filtre_deroulant_maquette.dart';
import 'package:esystem_church/maquette/interieurs_a_maquette.dart';
import 'package:esystem_church/screens/cultes_screen.dart';
import 'package:esystem_church/screens/finances_screen.dart';
import 'package:esystem_church/screens/membres_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/vitrine_esc.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Conformité PR194, lot admin, aligné maquette Cultes.
/// Membres Impression, CarteProchainCulte, Programme,
/// Présences Filtrer interrupteurs Scanner, Écodim titre
/// Écodim porte Scanner enfant, Finances cartes maquette.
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
  Church? get church => const Church(
    id: 'eglise-test',
    code: 'ESC-0001',
    name: 'Ministère Grâce Divine',
    nomTemple: 'Temple Shalom',
    city: 'Cocody',
    commune: 'Cocody',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );

  @override
  bool get canReadFinances => true;

  @override
  bool get canManageFinances => true;
}

class _ApiAdmin extends FauxApiService {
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

Future<void> _ouvrir(WidgetTester tester, Widget ecran) async {
  final api = _ApiAdmin();
  await tester.runAsync(
    () => api.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    ),
  );
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: _EtatFaux(api)),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        home: Scaffold(body: ecran),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 800)),
  );
  await tester.pump(const Duration(milliseconds: 500));
  expect(tester.takeException(), isNull);
}

Future<void> _chargerPolices() async {
  for (final famille in ['Inter', 'Roboto']) {
    final chargeur = FontLoader(famille);
    for (final fichier in [
      'Inter-Regular.ttf',
      'Inter-Medium.ttf',
      'Inter-SemiBold.ttf',
      'Inter-Bold.ttf',
    ]) {
      final octets = await File('assets/fonts/$fichier').readAsBytes();
      chargeur.addFont(Future.value(ByteData.sublistView(octets)));
    }
    await chargeur.load();
  }
  final fichierIcones = File(
    '${Platform.environment['HOME']}/workspace/tools/flutter-3.47.9/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (await fichierIcones.exists()) {
    final icones = FontLoader('MaterialIcons');
    icones.addFont(fichierIcones.readAsBytes().then(ByteData.sublistView));
    await icones.load();
  }
  final mono = FontLoader('JetBrainsMono');
  for (final fichier in [
    'JetBrainsMono-Regular.ttf',
    'JetBrainsMono-SemiBold.ttf',
    'JetBrainsMono-Bold.ttf',
  ]) {
    final octets = await File('assets/fonts/$fichier').readAsBytes();
    mono.addFont(Future.value(ByteData.sublistView(octets)));
  }
  await mono.load();
}

void main() {
  setUpAll(_chargerPolices);
  testWidgets('Membres, entête par onglet, Impression trois points', (
    tester,
  ) async {
    await _ouvrir(tester, const MembresScreen());
    for (final libelle in [
      'Départements',
      'Familles',
      'Cellules',
      'Impression',
    ]) {
      expect(find.text(libelle), findsOneWidget, reason: libelle);
    }
    expect(find.text('Tous'), findsWidgets);
    expect(find.byType(BoutonFlottantMaquette), findsNothing);
    expect(find.byTooltip('Nouveau membre'), findsOneWidget);
    expect(find.byTooltip('Invitation membre'), findsOneWidget);
    await tester.tap(find.byTooltip('Invitation membre'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Inviter'), findsOneWidget);
    expect(find.text('Importer'), findsOneWidget);
    expect(find.text('Visiteurs'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Impression'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Cartes et impression'), findsOneWidget);
    expect(find.byTooltip('Imprimer'), findsOneWidget);
    expect(find.byTooltip('Options, Membres, impression'), findsOneWidget);
    expect(find.byTooltip('Enregistrer'), findsNothing);
    expect(find.byType(ListeMaquette), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Départements, Écodim titre Écodim, porte Scanner enfant', (
    tester,
  ) async {
    await _ouvrir(tester, const MembresScreen());
    await tester.tap(find.text('Départements'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.scrollUntilVisible(
      find.text('Écodim'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.byType(ListeMaquette), findsWidgets);
    await tester.tap(find.text('Écodim'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Écodim'), findsWidgets);
    expect(find.text('Enfants & jeunesse'), findsNothing);
    expect(find.byTooltip('Ajouter un enfant'), findsOneWidget);
    await tester.tap(find.byTooltip('Plus d’actions'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Scanner enfant'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cultes CarteProchainCulte, Présences maquette', (tester) async {
    await _ouvrir(tester, const CultesScreen());
    expect(find.byType(CarteProchainCulte), findsOneWidget);
    expect(find.byType(SegmentsMaquette), findsOneWidget);
    expect(find.text('Culte'), findsWidgets);
    for (final libelle in ['Présences', 'Visiteurs']) {
      expect(find.text(libelle), findsOneWidget, reason: libelle);
    }
    expect(
      find.text('PROCHAIN CULTE').evaluate().length +
          find.text('DERNIER CULTE').evaluate().length,
      1,
    );
    expect(find.text('Programme'), findsNothing);
    expect(find.byTooltip('Programmer un culte'), findsOneWidget);
    await tester.tap(find.text('Présences'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Pointages'), findsNothing);
    expect(find.textContaining('GD-'), findsNothing);
    expect(
      find.byType(PaireFiltresDeroulantsMaquette<String, String?>),
      findsOneWidget,
    );
    expect(find.text('Filtrer'), findsOneWidget);
    expect(find.byType(InterrupteurPresence), findsWidgets);
    expect(find.byType(BoutonSmartCompact), findsWidgets);
    expect(find.text('Scanner'), findsOneWidget);
    expect(find.byType(ChiffresEsc), findsNothing);
    // Options du filtre, maquette exacte.
    await tester.tap(find.text('Filtrer'));
    await tester.pumpAndSettle();
    for (final libelle in ['Présents', 'Absents', 'Restants']) {
      expect(find.text(libelle), findsWidgets, reason: libelle);
    }
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Finances dessous, cartes maquette sans carré ancien', (
    tester,
  ) async {
    await _ouvrir(tester, const FinancesScreen(sectionInitiale: 1));
    expect(find.text('Solde'), findsOneWidget);
    expect(find.text('Comptes'), findsOneWidget);
    expect(find.text('Dîmes'), findsOneWidget);
    expect(find.text('Charges et social'), findsOneWidget);
    // Qui gère en bas de Caisse, recherche et mouvements d'abord.
    await tester.scrollUntilVisible(
      find.text('Qui gère'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Qui gère'), findsOneWidget);
    await tester.tap(find.text('Rapports'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.scrollUntilVisible(
      find.text('Dépôt SYCEBNL'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Dépôt SYCEBNL'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Registres SYCEBNL'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Registres SYCEBNL'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('capture membres impression 390', (tester) async {
    await _ouvrir(tester, const MembresScreen());
    await tester.tap(find.text('Impression'));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 800)),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pr194_admin_membres_impression_390.png'),
    );
  });

  testWidgets('capture cultes presences 390', (tester) async {
    await _ouvrir(tester, const CultesScreen(segmentInitial: 1));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pr194_admin_cultes_presences_390.png'),
    );
  });

  testWidgets('capture finances caisse 390', (tester) async {
    await _ouvrir(tester, const FinancesScreen(sectionInitiale: 1));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pr194_admin_finances_caisse_390.png'),
    );
  });

  testWidgets('capture membres tous 390', (tester) async {
    await _ouvrir(tester, const MembresScreen());
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pr194_admin_membres_tous_390.png'),
    );
  });

  testWidgets('capture cultes carte bleue 390', (tester) async {
    await _ouvrir(tester, const CultesScreen());
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pr194_admin_cultes_carte_bleue_390.png'),
    );
  });
}
