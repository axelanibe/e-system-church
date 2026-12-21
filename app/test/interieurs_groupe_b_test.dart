import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/enseignement_audio.dart';
import 'package:esystem_church/models/messagerie.dart';
import 'package:esystem_church/screens/abonnement_screen.dart';
import 'package:esystem_church/screens/bible_fidele_screen.dart';
import 'package:esystem_church/screens/depot_sycebnl_screen.dart';
import 'package:esystem_church/screens/enseignements_audio_screen.dart';
import 'package:esystem_church/screens/finances_screen.dart';
import 'package:esystem_church/screens/messagerie_liste_screen.dart';
import 'package:esystem_church/screens/registres_sycebnl_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/lecture_audio_bible.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:esystem_church/utils/plateforme.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Correction ciblée groupe B. Finances compactes, Bible audio
/// flottant, Messagerie tri smart, Enseignements et Abonnement
/// rangés. Données EXEMPLE seulement.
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
  bool get canManageFinances => true;
  @override
  bool get canReadFinances => true;
  @override
  Church? get church => const Church(
    id: 'mere-exemple',
    code: 'ESC-0001',
    name: 'Église Exemple Mère',
    city: 'Abidjan',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );
}

class _AudioFaux implements LecteurAudioBible {
  final List<String> textes = [];
  void Function()? onFin;
  int arrets = 0;
  @override
  Future<void> parler(
    String texte, {
    required String langue,
    required void Function() onFin,
    double vitesse = 1,
  }) async {
    textes.add(texte);
    this.onFin = onFin;
  }

  @override
  Future<void> arreter() async => arrets++;
}

Future<FauxApiService> _api(WidgetTester tester) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(
      identifiant: DemoAccounts.adminEmail,
      password: DemoAccounts.password,
    ),
  );
  return api;
}

Future<void> _pomper(
  WidgetTester tester,
  FauxApiService api,
  Widget ecran,
) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: _EtatFaux(api)),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(theme: AppTheme.theme, home: ecran),
    ),
  );
  await tester.pump(const Duration(seconds: 3));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUp(() => androidSansAchatForcePourTest = false);
  tearDown(() => androidSansAchatForcePourTest = null);
  test('messagerie tri smart, épinglées non lues récentes', () {
    ConversationMessagerie c(String id, String type, int nonLus, int jour) =>
        ConversationMessagerie(
          id: id,
          type: type,
          title: id,
          nonLus: nonLus,
          lastMessageAt: DateTime(2026, 12, jour),
        );
    final triees = trierConversationsSmart([
      c('recente-lue', 'directe', 0, 15),
      c('ancienne-non-lue', 'directe', 2, 10),
      c('pastorale', 'pastorale', 0, 1),
      c('groupe-non-lu', 'groupe_eglise', 1, 14),
      c('ancienne-lue', 'directe', 0, 2),
    ]);
    expect(triees.map((e) => e.id).toList(), [
      'pastorale',
      'groupe-non-lu',
      'ancienne-non-lue',
      'recente-lue',
      'ancienne-lue',
    ]);
  });

  testWidgets('finances rapports, avion gardé, surplus trois points', (
    tester,
  ) async {
    final api = await _api(tester);
    await _pomper(
      tester,
      api,
      const Scaffold(body: FinancesScreen(sectionInitiale: 3)),
    );
    expect(find.text('Finances'), findsOneWidget);
    expect(find.byTooltip('Plus d’actions'), findsOneWidget);
    expect(find.byTooltip('Enregistrer'), findsNothing);
    expect(find.byTooltip('Imprimer'), findsNothing);
    expect(find.byTooltip('Envoyer par mail'), findsOneWidget);
    expect(find.text('Modèle de rapport'), findsOneWidget);
    expect(find.text('Verrouillé'), findsWidgets);
    expect(find.textContaining('Rapport financier'), findsNothing);
    await expectLater(
      find.byType(FinancesScreen),
      matchesGoldenFile('goldens/groupe_b_finances_rapports_390.png'),
    );
    await tester.scrollUntilVisible(
      find.text('Registres SYCEBNL'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Dépôt SYCEBNL'), findsOneWidget);
    expect(find.text('Registres SYCEBNL'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('registres recherche filtres chiffres trois points', (
    tester,
  ) async {
    final api = await _api(tester);
    await tester.runAsync(() async {
      await api.createImmobilisation(
        libelle: 'Temple EXEMPLE',
        dateAcquisition: '2026-03-10',
        valeurAcquisition: 1000000,
        amortissementCumule: 250000,
      );
      await api.createImmobilisation(
        libelle: 'Véhicule EXEMPLE',
        dateAcquisition: '2026-04-10',
        valeurAcquisition: 500000,
        amortissementCumule: 0,
      );
    });
    await _pomper(tester, api, const RegistresSycebnlScreen());
    expect(find.text('Toutes · 2'), findsOneWidget);
    expect(find.text('Amorties · 1'), findsOneWidget);
    expect(find.text('Valeur nette'), findsOneWidget);
    expect(find.byTooltip('Plus d’actions'), findsNWidgets(2));
    expect(find.byTooltip('Modifier'), findsNothing);
    expect(find.byTooltip('Supprimer'), findsNothing);
    await expectLater(
      find.byType(RegistresSycebnlScreen),
      matchesGoldenFile('goldens/groupe_b_registres_390.png'),
    );
    await tester.enterText(find.byType(TextField).first, 'véhicule');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Véhicule EXEMPLE'), findsOneWidget);
    expect(find.text('Temple EXEMPLE'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dépôt compact chiffres détail au toucher', (tester) async {
    final api = await _api(tester);
    await _pomper(tester, api, const DepotSycebnlScreen());
    expect(find.textContaining('e-impots'), findsNothing);
    expect(find.text('Seuil'), findsOneWidget);
    expect(find.text('Échéance'), findsOneWidget);
    expect(find.text('Statut'), findsWidgets);
    expect(find.text('Détail du dépôt'), findsOneWidget);
    // Fond blanc pur, golden binaire non poussable connecteur.
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
      const Color(0xFFFFFFFF),
    );
    await tester.tap(find.text('Détail du dépôt'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('e-impots.gouv.ci'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('bible audio flottant lecture pause progression', (tester) async {
    final api = await _api(tester);
    final audio = _AudioFaux();
    await _pomper(
      tester,
      api,
      Scaffold(body: BibleFideleScreen(lecteurAudio: audio)),
    );
    // Le chapitre initial enchaîne assets réels et latences :
    // alterner temps réel et pompes jusqu'au texte chargé.
    for (var i = 0; i < 10; i++) {
      if (find.text('Louis Segond 1910').evaluate().isNotEmpty) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.byKey(const Key('audio-flottant-bible')), findsOneWidget);
    expect(find.byKey(const Key('outil-bible-ecouter')), findsNothing);
    expect(find.text('Louis Segond 1910'), findsOneWidget);
    expect(find.textContaining('Genèse 1,'), findsNothing);
    await tester.tap(find.byKey(const Key('bouton-audio-bible')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Pause'), findsOneWidget);
    expect(find.textContaining('Verset 1 sur'), findsOneWidget);
    await expectLater(
      find.byType(BibleFideleScreen),
      matchesGoldenFile('goldens/groupe_b_bible_audio_390.png'),
    );
    await tester.tap(find.byKey(const Key('bouton-audio-bible')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Reprendre'), findsOneWidget);
    expect(audio.arrets, greaterThan(0));
    await tester.tap(find.byKey(const Key('bouton-audio-bible')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Pause'), findsOneWidget);
    await tester.tap(find.byKey(const Key('arreter-audio-bible')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Écouter'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('messagerie compteurs puces, modération trois points', (
    tester,
  ) async {
    final api = await _api(tester);
    await tester.runAsync(() async {
      final directe = await api.creerConversationMessagerie(
        type: 'directe',
        participantMemberIds: ['demo-m-002'],
      );
      await api.envoyerMessageConversation(
        directe.id,
        content: 'Bonjour EXEMPLE.',
      );
    });
    await _pomper(tester, api, const MessagerieListeScreen());
    expect(find.text('Toutes'), findsOneWidget);
    expect(find.textContaining('conversation'), findsNothing);
    expect(find.byTooltip('Modération'), findsNothing);
    expect(find.byTooltip('Plus d’actions'), findsOneWidget);
    expect(find.text('Conversation directe'), findsNothing);
    await expectLater(
      find.byType(MessagerieListeScreen),
      matchesGoldenFile('goldens/groupe_b_messagerie_390.png'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('enseignements rangés, lecture seule, trois points', (
    tester,
  ) async {
    final api = await _api(tester);
    api.enseignementsAudioTest.add(
      EnseignementAudio(
        id: 'ens-exemple',
        titre: 'Enseignement EXEMPLE',
        orateur: 'Orateur EXEMPLE',
        datePredication: '2026-12-01',
        dureeSecondes: 1800,
        audioMime: 'audio/mpeg',
        audioTailleOctets: 1024,
        statut: 'publie',
        visibilite: 'membres',
        createdAt: DateTime(2026, 12, 1),
      ),
    );
    await _pomper(tester, api, const EnseignementsAudioScreen());
    expect(find.text('Publiés · 1'), findsWidgets);
    expect(find.text('Stockage partagé'), findsNothing);
    expect(find.text('Nouvel enseignement'), findsNothing);
    expect(find.byTooltip('Nouvel enseignement'), findsOneWidget);
    expect(find.byTooltip('Plus d’actions'), findsWidgets);
    expect(find.byTooltip('Télécharger'), findsNothing);
    expect(find.byTooltip('Signaler'), findsNothing);
    await expectLater(
      find.byType(EnseignementsAudioScreen),
      matchesGoldenFile('goldens/groupe_b_enseignements_390.png'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('abonnement compact, avantages au toucher, factures triées', (
    tester,
  ) async {
    final api = await _api(tester);
    api.facturesAbonnement = [
      {
        'numero': 'FAC-ANCIENNE',
        'montant_fcfa': 200000,
        'statut': 'payee',
        'created_at': '2025-01-01',
        'duree_annees': 1,
      },
      {
        'numero': 'FAC-RECENTE',
        'montant_fcfa': 200000,
        'statut': 'en_attente',
        'created_at': '2026-01-01',
        'duree_annees': 1,
      },
    ];
    await _pomper(tester, api, const AbonnementScreen());
    expect(find.text('Avantages'), findsOneWidget);
    expect(find.text('Enseignements'), findsNothing);
    expect(find.textContaining('Tout inclus'), findsNothing);
    expect(find.text('Annexes couvertes'), findsNothing);
    expect(find.text('Durée'), findsOneWidget);
    expect(find.byKey(const Key('duree-segmentee')), findsOneWidget);
    await expectLater(
      find.byType(AbonnementScreen),
      matchesGoldenFile('goldens/groupe_b_abonnement_390.png'),
    );
    await tester.tap(find.text('Factures'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Toutes · 2'), findsOneWidget);
    expect(find.text('Payées · 1'), findsOneWidget);
    final recente = tester.getTopLeft(find.text('FAC-RECENTE')).dy;
    final ancienne = tester.getTopLeft(find.text('FAC-ANCIENNE')).dy;
    expect(recente, lessThan(ancienne));
    expect(tester.takeException(), isNull);
  });
}
