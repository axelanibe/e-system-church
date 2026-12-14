import 'faux_api_service.dart';
import 'faux_donnees.dart';
import 'package:esystem_church/models/enseignement_audio.dart';
import 'package:esystem_church/screens/enseignements_audio_screen.dart';
import 'package:esystem_church/screens/lecteur_enseignement_screen.dart';
import 'package:esystem_church/screens/register_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/state/app_state.dart';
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

void main() {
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
    expect(find.text('Enseignements audio'), findsOneWidget);
    expect(find.text('La foi qui déplace EXEMPLE'), findsOneWidget);
    expect(find.textContaining('Pasteur EXEMPLE'), findsOneWidget);
    expect(find.textContaining('06/12/2026'), findsOneWidget);
    expect(find.textContaining('42 min'), findsOneWidget);
    // Le membre ne voit ni quota ni publication ni modération.
    expect(find.text('Espace enseignements'), findsNothing);
    expect(find.text('Publier un enseignement'), findsNothing);
    expect(find.text('Retirer'), findsNothing);
    expect(find.byIcon(Icons.arrow_back), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('liste vide membre, message honnête', (tester) async {
    final api = await _connecter(tester);
    await _pomper(tester, const EnseignementsAudioScreen(), api);
    expect(
      find.text('Aucun enseignement audio pour le moment.'),
      findsOneWidget,
    );
  });

  testWidgets('admin 390 px, quota, modération, approuver', (tester) async {
    final api = await _connecter(tester);
    api.enseignementsAudioTest.addAll([_enAttente, _publie]);
    await _pomper(tester, const EnseignementsAudioScreen(), api, admin: true);
    expect(find.text('Espace enseignements'), findsOneWidget);
    expect(find.textContaining('30 Mo utilisés'), findsOneWidget);
    expect(find.textContaining('Reste'), findsOneWidget);
    expect(find.text('À modérer (1)'), findsOneWidget);
    expect(find.text('Approuver'), findsOneWidget);
    final bouton = tester.getSize(find.widgetWithText(TextButton, 'Approuver'));
    expect(bouton.height, greaterThanOrEqualTo(44));
    await tester.tap(find.text('Approuver'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.enseignementsAudioTest.first.statut, 'publie');
    expect(find.text('À modérer (1)'), findsNothing);
  });

  testWidgets('admin, suppression confirmée retire la ligne', (tester) async {
    final api = await _connecter(tester);
    api.enseignementsAudioTest.add(_publie);
    await _pomper(tester, const EnseignementsAudioScreen(), api, admin: true);
    await tester.tap(find.byTooltip('Supprimer'));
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
    expect(find.textContaining('non encore configuré'), findsOneWidget);
    final bouton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Publier un enseignement'),
    );
    expect(bouton.onPressed, isNull);
  });

  testWidgets('lecteur 390 px, métadonnées, télécharger, limite dite', (
    tester,
  ) async {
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
    expect(
      find.text('Gardez l’application ouverte pendant l’écoute.'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.arrow_back), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('jauge alerte à 80 pour cent, packs prix à configurer', (
    tester,
  ) async {
    final api = await _connecter(tester);
    api.enseignementsAudioTest.add(_publie);
    // 1,7 Go utilisés sur base 2 Go, au-delà de 80 pour cent.
    api.utilisePoolTestOctets = (1.7 * 1024 * 1024 * 1024).round();
    await _pomper(tester, const EnseignementsAudioScreen(), api, admin: true);
    expect(find.textContaining('80 pour cent atteint'), findsOneWidget);
    final jauge = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(jauge.color, isNotNull);
    expect(find.text('Pack 5 Go'), findsOneWidget);
    expect(find.text('Pack 10 Go'), findsOneWidget);
    expect(find.text('Pack 25 Go'), findsOneWidget);
    expect(find.text('Prix à configurer par la plateforme'), findsNWidgets(3));
  });

  testWidgets('pack prix configuré, devise du pays affichée', (tester) async {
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
    expect(find.text('5000 FCFA'), findsOneWidget);
    expect(find.textContaining('packs 5 Go'), findsOneWidget);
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
    expect(find.textContaining('Annexe EXEMPLE'), findsOneWidget);
    await tester.ensureVisible(find.text('Limite'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Limite'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Limite de Annexe EXEMPLE'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '1');
    await tester.tap(find.widgetWithText(FilledButton, 'Poser'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.detailPoolTest.last.limiteOctets, 1024 * 1024 * 1024);
    expect(find.textContaining('sur limite 1 Go'), findsOneWidget);
  });

  testWidgets('commande pack au paiement, total figé annoncé', (tester) async {
    final api = await _connecter(tester);
    await _pomper(tester, const EnseignementsAudioScreen(), api, admin: true);
    await tester.ensureVisible(find.text('Choisir').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Choisir').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('total se fige au paiement'), findsOneWidget);
    expect(
      find.textContaining('exige un nouveau paiement'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Commander'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(api.packsEnAttenteTest.single.tailleGo, 5);
    expect(
      find.textContaining('en attente de paiement'),
      findsWidgets,
    );
  });

  testWidgets('inscription, pack capacité optionnel', (tester) async {
    await _connecter(tester);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: _EtatFaux(FauxApiService()),
        child: const MaterialApp(home: RegisterScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Espace enseignements, optionnel'), findsOneWidget);
    expect(find.text('Aucun pack'), findsOneWidget);
    expect(find.text('Pack 5 Go'), findsOneWidget);
    expect(find.text('Pack 10 Go'), findsOneWidget);
    expect(find.text('Pack 25 Go'), findsOneWidget);
    expect(
      find.textContaining('Total figé au paiement seulement'),
      findsOneWidget,
    );
  });
}
