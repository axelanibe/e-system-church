import 'faux_api_service.dart';
import 'faux_donnees.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/enseignement_audio.dart';
import 'package:esystem_church/screens/abonnement_screen.dart';
import 'package:esystem_church/screens/enseignements_audio_screen.dart';
import 'package:esystem_church/screens/lecteur_enseignement_screen.dart';
import 'package:esystem_church/screens/register_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/utils/plateforme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Enseignements audio (lot 9) : liste membre, quota et
/// modération admin, suppression, lecteur. Écran 390 px.
/// Données EXEMPLE uniquement, aucun audio réel.
class _EtatFaux extends AppState {
  _EtatFaux(this._api, {this.admin = false});

  final ApiService _api;
  final bool admin;

  @override
  ApiService get api => _api;

  @override
  bool get isAdmin => admin;

  @override
  bool get canManageMembers => admin;
  @override
  Church? get church => const Church(
    id: 'mere-exemple',
    code: 'ESC-0001',
    name: 'Église Exemple',
    city: 'Abidjan',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );
}

const _publie = EnseignementAudio(
  id: 'test-audio-publie',
  titre: 'La foi qui déplace EXEMPLE',
  orateur: 'Pasteur EXEMPLE',
  datePredication: '2026-12-06',
  dureeSecondes: 2520,
  audioMime: 'audio/mpeg',
  audioTailleOctets: 20 * 1024 * 1024,
  statut: 'publie',
);

const _enAttente = EnseignementAudio(
  id: 'test-audio-attente',
  titre: 'Enseignement en attente EXEMPLE',
  orateur: 'Responsable EXEMPLE',
  datePredication: '2026-12-07',
  dureeSecondes: 1800,
  audioMime: 'audio/mpeg',
  audioTailleOctets: 10 * 1024 * 1024,
  statut: 'en_attente',
);

Future<FauxApiService> _connecter(WidgetTester tester) async {
  final api = FauxApiService();
  await tester.runAsync(
    () =>
        api.login(identifiant: DemoAccounts.membreEmail, password: 'demo1234'),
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
  FauxApiService api, {
  bool admin = false,
}) async {
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: _EtatFaux(api, admin: admin),
      child: MaterialApp(home: ecran),
    ),
  );
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _ouvrirStockage(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Plus d’actions').first);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Stockage partagé'));
  await tester.pumpAndSettle();
}

Future<void> _fermerFeuille(WidgetTester tester) async {
  Navigator.of(tester.element(find.text('Stockage partagé'))).pop();
  await tester.pumpAndSettle();
}

void main() {
  // Achat site seulement, Android simulé avec achat.
  setUp(() => androidSansAchatForcePourTest = false);
  tearDown(() => androidSansAchatForcePourTest = null);

  test('modèle, durée et taille lisibles', () {
    expect(_publie.dureeLisible, '42 min');
    expect(
      const EnseignementAudio(
        id: 'x',
        titre: 'x',
        datePredication: '2026-12-06',
        dureeSecondes: 3900,
      ).dureeLisible,
      '1 h 05',
    );
    expect(tailleAudioLisible(20 * 1024 * 1024), '20 Mo');
    expect(tailleAudioLisible(2 * 1024 * 1024 * 1024), '2 Go');
    final page = EnseignementsAudioPage.fromJson({
      'items': [
        {
          'id': 'a',
          'titre': 'Titre EXEMPLE',
          'orateur': 'Orateur EXEMPLE',
          'date_predication': '2026-12-06',
          'duree_secondes': 600,
          'statut': 'publie',
          'a_audio': true,
        },
      ],
      'quota': {
        'utilise_octets': 100,
        'quota_octets': 1000,
        'restant_octets': 900,
      },
      'stockage_disponible': true,
    });
    expect(page.items.single.titre, 'Titre EXEMPLE');
    expect(page.quota.partUtilisee, 0.1);
    expect(page.stockageDisponible, isTrue);
  });

  testWidgets('liste membre 390 px, titre orateur date durée', (tester) async {
    final api = await _connecter(tester);
    api.enseignementsAudioTest.add(_publie);
    await _pomper(tester, const EnseignementsAudioScreen(), api);
    // Titre sans le mot audio, maquette actuelle.
    expect(find.text('Enseignements audio'), findsNothing);
    expect(find.text('Enseignements'), findsOneWidget);
    expect(find.text('Enseignements (1)'), findsNothing);
    // Compteur une seule fois, dans la puce filtre.
    expect(find.text('Publiés · 1'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('La foi qui déplace EXEMPLE'), findsOneWidget);
    expect(find.textContaining('Pasteur EXEMPLE'), findsOneWidget);
    expect(find.textContaining('06/12/2026'), findsOneWidget);
    expect(find.textContaining('42 min'), findsOneWidget);
    // Le membre ne voit ni quota ni publication ni modération.
    expect(find.text('Stockage partagé'), findsNothing);
    expect(find.text('Nouvel enseignement'), findsNothing);
    expect(find.text('Retirer'), findsNothing);
    expect(find.byIcon(Icons.arrow_back), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('liste vide membre, message honnête', (tester) async {
    final api = await _connecter(tester);
    await _pomper(tester, const EnseignementsAudioScreen(), api);
    expect(find.text('Aucun enseignement.'), findsOneWidget);
  });

  testWidgets('admin 390 px, quota, modération, approuver', (tester) async {
    final api = await _connecter(tester);
    api.enseignementsAudioTest.addAll([_enAttente, _publie]);
    await _pomper(tester, const EnseignementsAudioScreen(), api, admin: true);
    expect(find.text('Stockage partagé'), findsNothing);
    await _ouvrirStockage(tester);
    expect(find.text('Stockage partagé'), findsOneWidget);
    expect(find.textContaining('30 Mo sur'), findsOneWidget);
    expect(find.text('Augmenter'), findsOneWidget);
    await _fermerFeuille(tester);
    expect(find.text('À modérer · 1'), findsOneWidget);
    await tester.tap(find.byTooltip('Plus d’actions').at(1));
    await tester.pumpAndSettle();
    expect(find.text('Approuver'), findsOneWidget);
    await tester.tap(find.text('Approuver'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.enseignementsAudioTest.first.statut, 'publie');
    expect(find.text('À modérer · 0'), findsOneWidget);
  });

  testWidgets('admin, suppression confirmée retire la ligne', (tester) async {
    final api = await _connecter(tester);
    api.enseignementsAudioTest.add(_publie);
    await _pomper(tester, const EnseignementsAudioScreen(), api, admin: true);
    await tester.tap(find.byTooltip('Plus d’actions').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Supprimer définitivement'), findsOneWidget);
    // Bouton de confirmation du dialogue existant.
    final confirmer = find.widgetWithText(FilledButton, 'Supprimer');
    expect(confirmer, findsWidgets);
    await tester.tap(confirmer.last);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.enseignementsAudioTest, isEmpty);
    expect(find.text('La foi qui déplace EXEMPLE'), findsNothing);
  });

  testWidgets('stockage indisponible, publication fermée et dite', (
    tester,
  ) async {
    final api = await _connecter(tester);
    api.stockageAudioTestDisponible = false;
    await _pomper(tester, const EnseignementsAudioScreen(), api, admin: true);
    expect(find.text('Publication fermée.'), findsNothing);
    final bouton = tester.widget<IconButton>(
      find.ancestor(
        of: find.byTooltip('Nouvel enseignement'),
        matching: find.byType(IconButton),
      ),
    );
    expect(bouton.onPressed, isNull);
  });

  testWidgets('lecteur 390 px, métadonnées, télécharger', (tester) async {
    await _connecter(tester);
    await tester.pumpWidget(
      const MaterialApp(
        home: LecteurEnseignementScreen(
          enseignement: _publie,
          urlAudio: '',
          urlTelechargement: 'https://exemple.test/audio?telecharger=1',
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Retour'), findsOneWidget);
    expect(find.text('La foi qui déplace EXEMPLE'), findsOneWidget);
    expect(find.textContaining('Pasteur EXEMPLE'), findsOneWidget);
    expect(find.textContaining('42 min'), findsOneWidget);
    expect(find.textContaining('Audio indisponible'), findsOneWidget);
    expect(find.text('Télécharger'), findsOneWidget);
    final telecharger = tester.getSize(
      find.widgetWithText(OutlinedButton, 'Télécharger'),
    );
    expect(telecharger.height, greaterThanOrEqualTo(44));
    // PR221, aucune écriture explicative dans le lecteur.
    expect(
      find.text('Gardez l’application ouverte pendant l’écoute.'),
      findsNothing,
    );
    expect(find.byIcon(Icons.arrow_back), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('jauge alerte, aucun pack Enseignements', (tester) async {
    final api = await _connecter(tester);
    api.enseignementsAudioTest.add(_publie);
    // 1,7 Go utilisés sur base 2 Go, au-delà de 80 pour cent.
    api.utilisePoolTestOctets = (1.7 * 1024 * 1024 * 1024).round();
    await _pomper(tester, const EnseignementsAudioScreen(), api, admin: true);
    await _ouvrirStockage(tester);
    final jauge = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(jauge.color, isNotNull);
    expect(find.text('Stockage partagé'), findsOneWidget);
    expect(find.textContaining('Pack 5 Go'), findsNothing);
    expect(find.textContaining('Prix'), findsNothing);
    expect(find.text('Choisir'), findsNothing);
  });

  testWidgets('stockage total packs inclus, aucun prix', (tester) async {
    final api = await _connecter(tester);
    api.cataloguePacksTest = const [
      PackCatalogue(
        tailleGo: 5,
        prixMontant: 5000,
        prixDevise: 'FCFA',
        pays: 'CI',
        etat: 'configure',
      ),
      PackCatalogue(tailleGo: 10),
      PackCatalogue(tailleGo: 25),
    ];
    api.packsAudioTestGo = [5];
    await _pomper(tester, const EnseignementsAudioScreen(), api, admin: true);
    expect(find.text('5000 FCFA'), findsNothing);
    await _ouvrirStockage(tester);
    expect(find.textContaining('sur 7 Go'), findsOneWidget);
  });

  testWidgets('limite annexe posée par la mère', (tester) async {
    final api = await _connecter(tester);
    api.detailPoolTest = const [
      EglisePoolDetail(
        churchId: 'mere-test',
        nom: 'Église mère EXEMPLE',
        estMere: true,
        utiliseOctets: 100 * 1024 * 1024,
      ),
      EglisePoolDetail(
        churchId: 'annexe-test',
        nom: 'Annexe EXEMPLE',
        utiliseOctets: 50 * 1024 * 1024,
      ),
    ];
    await _pomper(tester, const EnseignementsAudioScreen(), api, admin: true);
    await _ouvrirStockage(tester);
    expect(find.textContaining('Annexe EXEMPLE'), findsOneWidget);
    await tester.ensureVisible(find.text('Limite'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Limite'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Limite de Annexe EXEMPLE'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '1');
    await tester.tap(find.widgetWithText(FilledButton, 'Poser'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.detailPoolTest.last.limiteOctets, 1024 * 1024 * 1024);
    expect(find.text('Stockage partagé'), findsOneWidget);
  });

  testWidgets('stockage smart mère répartition demande', (tester) async {
    final api = await _connecter(tester);
    api.detailPoolTest = const [
      EglisePoolDetail(
        churchId: 'mere',
        nom: 'Mère',
        estMere: true,
        utiliseOctets: 100 * 1024 * 1024,
      ),
      EglisePoolDetail(
        churchId: 'tutelle',
        nom: 'Tutelle',
        utiliseOctets: 50 * 1024 * 1024,
        limiteOctets: 1024 * 1024 * 1024,
        reserveOctets: 512 * 1024 * 1024,
      ),
    ];
    api.demandesEspaceTest = [
      const DemandeEspace(
        id: 'd1',
        churchId: 'tutelle',
        nom: 'Tutelle',
        demandeOctets: 512 * 1024 * 1024,
      ),
    ];
    await _pomper(tester, const AbonnementScreen(), api, admin: true);
    await tester.scrollUntilVisible(
      find.text('Stockage partagé'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('réserve'), findsOneWidget);
    expect(find.text('Répartir Tutelle'), findsOneWidget);
    expect(find.text('Accepter'), findsOneWidget);
    await expectLater(
      find.byType(AbonnementScreen),
      matchesGoldenFile('goldens/stockage_partage_smart_390.png'),
    );
    await tester.ensureVisible(find.text('Répartir Tutelle'));
    await tester.pump();
    await tester.tap(find.text('Répartir Tutelle'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(Slider), findsNWidgets(2));
    expect(find.textContaining('Limites distribuées'), findsOneWidget);
  });
  testWidgets('stockage smart tutelle demande sans packs', (tester) async {
    final api = await _connecter(tester);
    api.estMerePoolTest = false;
    api.detailPoolTest = const [
      EglisePoolDetail(
        churchId: 'tutelle',
        nom: 'Tutelle',
        utiliseOctets: 50 * 1024 * 1024,
      ),
    ];
    await _pomper(
      tester,
      const AbonnementScreen(vueAnnexe: true),
      api,
      admin: true,
    );
    await tester.scrollUntilVisible(
      find.text('Stockage partagé'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Demander espace'), findsOneWidget);
    expect(find.text('Packs d’espace'), findsNothing);
  });
  testWidgets('sélection pack sans paiement séparé, facture ensuite', (
    tester,
  ) async {
    final api = await _connecter(tester);
    api.cataloguePacksTest = const [
      PackCatalogue(
        tailleGo: 5,
        prixMontant: 5000,
        prixDevise: 'FCFA',
        pays: 'CI',
        etat: 'configure',
      ),
      PackCatalogue(tailleGo: 10),
      PackCatalogue(tailleGo: 25),
    ];
    await _pomper(tester, const AbonnementScreen(), api, admin: true);
    await tester.scrollUntilVisible(
      find.text('Choisir').first,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Choisir').first);
    await tester.pump(const Duration(milliseconds: 300));
    // Sélection seule, aucune feuille, aucune commande.
    expect(find.text('Paiement'), findsNothing);
    expect(find.text('Choisi'), findsOneWidget);
    expect(find.text('Durée du pack'), findsOneWidget);
    expect(api.appelsCommandePaypal, 0);
    await tester.scrollUntilVisible(
      find.text('Récapitulatif'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Abonnement, 1 an'), findsOneWidget);
    expect(find.text('Pack 5 Go, 1 an'), findsOneWidget);
    expect(find.text('155 000 FCFA'), findsWidgets);
  });

  testWidgets('inscription sans pack, packs au paiement seulement', (
    tester,
  ) async {
    await _connecter(tester);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _EtatFaux(FauxApiService()),
        child: const MaterialApp(home: RegisterScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Espace enseignements, optionnel'), findsNothing);
    expect(find.text('Aucun pack'), findsNothing);
    expect(find.text('Pack 5 Go'), findsNothing);
    expect(find.text('Pack 10 Go'), findsNothing);
    expect(find.text('Pack 25 Go'), findsNothing);
    expect(find.text('Créer mon église'), findsOneWidget);
  });
}
