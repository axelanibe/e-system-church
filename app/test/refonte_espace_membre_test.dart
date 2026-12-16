import 'faux_api_service.dart';
import 'faux_donnees.dart';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/bible.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/cultes.dart';
import 'package:esystem_church/models/member.dart';
import 'package:esystem_church/screens/bible_fidele_screen.dart';
import 'package:esystem_church/screens/culte_detail_fidele_screen.dart';
import 'package:esystem_church/screens/fidele_home_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/messagerie_lecture_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/services/verset_du_jour.dart';
import 'package:esystem_church/widgets/carte_membre_visuelle.dart';
import 'package:esystem_church/widgets/compte_rebours.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Refonte de l'espace membre (maquette validée le 24 novembre 2026) :
/// héros compact en dégradé violet royal, bannière Verset + Prière
/// sans l'emplacement « Le texte s'affichera ici. », tuiles d'actions
/// rapides sur une ligne, sections secondaires en accordéons sous
/// « Mon église », compte à rebours partagé, détail du culte, pass
/// vertical de la carte, Bible avec ses sélecteurs Livre et Chapitre
/// gardés. Données EXEMPLE uniquement, jamais de données réelles.
class _EtatFaux extends AppState {
  _EtatFaux(this._api, {this.eglise});

  final ApiService _api;
  final Church? eglise;

  @override
  ApiService get api => _api;

  @override
  Church? get church => eglise ?? super.church;
}

const _eglisePlateau = Church(
  id: DemoIds.plateau,
  code: 'GD-PLAT',
  name: 'Grâce Divine — Plateau',
  status: 'active',
);

const _culteAvenir = Culte(
  id: 'test-culte-avenir',
  titre: 'Culte EXEMPLE',
  dateHeure: '2027-01-04T09:00',
  lieu: 'Temple EXEMPLE',
  orateur: 'Pasteur EXEMPLE',
);

const _membre = Member(
  id: 'demo-m-001',
  matricule: 'GD-001',
  fullName: 'Awa Koné',
  status: 'actif',
  createdAt: null,
);

/// Bible en mémoire (pas d'asset) : les sélecteurs Livre et Chapitre
/// s'affichent sans charger les fichiers LSG. Canon complet (66 livres)
/// et non trois livres seulement : le verset du jour tourne sur 26
/// références de livres variés selon le jour de l'année, un canon
/// partiel faisait échouer le chargement du verset la plupart des
/// jours et masquait la bannière « Verset du jour ».
class _ApiBibleRefonte extends FauxApiService {
  static final _canon = <LivreBible>[
    for (var i = 0; i < codesCanonBible.length; i++)
      LivreBible(
        code: codesCanonBible[i],
        nom: codesCanonBible[i],
        testament: i < 39 ? 'ancien' : 'nouveau',
        chapitres: 50,
      ),
  ];

  @override
  Future<List<VersionBible>> getVersionsBible() async => const [
    VersionBible(
      id: 'lsg1910',
      nom: 'Louis Segond 1910',
      langue: 'fr',
      livres: 66,
      versets: 31170,
    ),
  ];

  @override
  Future<List<LivreBible>> getLivresBible({String version = 'lsg1910'}) async =>
      List.unmodifiable(_canon);

  @override
  Future<ChapitreBible> getChapitreBible({
    required String code,
    required int chapitre,
    String version = 'lsg1910',
  }) async {
    final livre = _canon.firstWhere((l) => l.code == code);
    return ChapitreBible(
      livre: livre.nom,
      code: code,
      chapitre: chapitre,
      chapitres: livre.chapitres,
      versets: [
        for (var n = 1; n <= 3; n++)
          VersetBible(numero: n, texte: 'Verset EXEMPLE $code $chapitre:$n.'),
      ],
    );
  }
}

Future<FauxApiService> _connecter(
  WidgetTester tester, {
  String identifiant = DemoAccounts.membreEmail,
}) async {
  final api = FauxApiService();
  await tester.runAsync(
    () => api.login(identifiant: identifiant, password: 'demo1234'),
  );
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  return api;
}

Future<void> _pomper(
  WidgetTester tester,
  Widget ecran,
  FauxApiService api, {
  Church? eglise,
}) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(
          value: _EtatFaux(api, eglise: eglise),
        ),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(home: Scaffold(body: ecran)),
    ),
  );
  // Pompes manuelles, pas pumpAndSettle : le compte à rebours tourne
  // sur un minuteur périodique.
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(seconds: 3));
  await tester.pump(const Duration(milliseconds: 300));
}

/// Démonte l'écran pompé : annule le minuteur périodique du compte
/// à rebours, sinon le test échoue (« Timer is still pending »).
Future<void> _demonter(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: SizedBox()));
}

void main() {
  setUp(() => MessagerieLectureService.instance.reinitialiserPourTests());

  group('Bible : sélecteurs Livre et Chapitre gardés', () {
    testWidgets('Livre, Chapitre, recherche et grille présents', (
      tester,
    ) async {
      final api = _ApiBibleRefonte();
      await tester.runAsync(
        () => api.login(
          identifiant: DemoAccounts.membreEmail,
          password: 'demo1234',
        ),
      );
      tester.view.physicalSize = const Size(390, 2000);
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
            theme: AppTheme.themePourFacteur(1.0),
            home: const Scaffold(body: BibleFideleScreen()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('selecteur-livre')), findsOneWidget);
      expect(find.byKey(const Key('selecteur-chapitre')), findsOneWidget);
      // Outils en icônes, maquette exacte, aucune feuille doublon.
      expect(find.byKey(const Key('outil-bible-recherche')), findsOneWidget);
      expect(find.byKey(const Key('outil-bible-ecouter')), findsNothing);
      expect(find.byKey(const Key('audio-flottant-bible')), findsOneWidget);
      expect(find.byKey(const Key('outil-bible-dico')), findsOneWidget);
      expect(find.byKey(const Key('outil-bible-ecole')), findsOneWidget);
      expect(find.byKey(const Key('outil-bible-quiz')), findsOneWidget);
      expect(find.byKey(const Key('outil-bible-notes')), findsOneWidget);
      // Verset du jour retiré de l'onglet Bible (refonte web28,
      // point 5) : il reste sur l'accueil seulement.
      expect(find.text('Verset du jour'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Compte à rebours partagé', () {
    testWidgets('jours et heures calculés depuis la date réelle', (
      tester,
    ) async {
      final date = DateTime.now().add(
        const Duration(days: 2, hours: 3, minutes: 25),
      );
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: CompteRebours(date: date))),
      );
      expect(find.text('2'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('Jours'), findsOneWidget);
      expect(find.text('Heures'), findsOneWidget);
      expect(find.text('Minutes'), findsOneWidget);
      await _demonter(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sans date : trois tirets', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: CompteRebours(date: null))),
      );
      expect(find.text('--'), findsNWidgets(3));
      await _demonter(tester);
      expect(tester.takeException(), isNull);
    });
  });

  group('Détail du culte', () {
    testWidgets('titre, lieu, orateur, compte à rebours, retour', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: CulteDetailFideleScreen(culte: _culteAvenir)),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Culte EXEMPLE'), findsOneWidget);
      expect(find.text('Temple EXEMPLE'), findsOneWidget);
      expect(find.text('Pasteur EXEMPLE'), findsOneWidget);
      expect(find.text('Retour au prochain culte'), findsOneWidget);
      expect(find.text('Jours'), findsOneWidget);
      await _demonter(tester);
      expect(tester.takeException(), isNull);
    });
  });

  group('Carte : pass vertical', () {
    testWidgets('nom, matricule, QR réel, code de vérification', (
      tester,
    ) async {
      final api = FauxApiService();
      await tester.runAsync(
        () => api.login(
          identifiant: DemoAccounts.adminEmail,
          password: 'demo1234',
        ),
      );
      tester.view.physicalSize = const Size(390, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(
              value: _EtatFaux(api, eglise: _eglisePlateau),
            ),
            ChangeNotifierProvider<PreferencesLocales>.value(
              value: PreferencesLocales(),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: CarteMembreVisuelle(
                  member: _membre,
                  qrData: 'GD-PLAT:GD-001',
                  vertical: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Awa Koné'), findsOneWidget);
      expect(find.text('GD-001 · Église mère'), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(find.textContaining('GD-PLAT:GD-001'), findsOneWidget);
      expect(find.text('Carte de membre'), findsOneWidget);
      expect(find.text('Grâce Divine — Plateau'), findsOneWidget);
      expect(find.text('Code église'), findsOneWidget);
      expect(find.text('GD-PLAT'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Accueil refonte lot 2', () {
    testWidgets('salutation et devise grise, sans héros carte', (tester) async {
      final api = await _connecter(tester);
      api.definirCultes([_culteAvenir]);
      api.definirActivites([]);
      await _pomper(
        tester,
        FideleHomeScreen(maintenant: DateTime(2026, 12, 14)),
        api,
      );
      expect(find.textContaining('Bonjour'), findsOneWidget);
      expect(find.text('Tu es un don de Dieu'), findsOneWidget);
      // La carte vit dans l’onglet Carte, pas en héros d’accueil.
      expect(find.text('Ma carte'), findsNothing);
      expect(find.text('Cotisation'), findsOneWidget);
      await _demonter(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Verset du jour réel, aucun texte inventé, '
        'jamais l’emplacement vide', (tester) async {
      final api = await _connecter(tester);
      api.definirCultes([_culteAvenir]);
      api.definirActivites([]);
      tester.view.physicalSize = const Size(390, 4000);
      await _pomper(
        tester,
        FideleHomeScreen(maintenant: DateTime(2026, 12, 14)),
        api,
      );
      expect(find.text('Verset du jour'), findsOneWidget);
      expect(
        find.textContaining('Un moment calme pour commencer la journée.'),
        findsNothing,
      );
      expect(
        find.textContaining('Texte à confirmer par la structure.'),
        findsNothing,
      );
      expect(find.text('Le texte s’affichera ici.'), findsNothing);
      await _demonter(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('actions lot 1, cotisation et rendez-vous seulement', (
      tester,
    ) async {
      final api = await _connecter(tester);
      api.definirCultes([_culteAvenir]);
      api.definirActivites([]);
      tester.view.physicalSize = const Size(390, 4000);
      await _pomper(
        tester,
        FideleHomeScreen(maintenant: DateTime(2026, 12, 14)),
        api,
      );
      for (final libelle in [
        'Sermon vivant',
        'Enseignements',
        'Cotisation',
        'Rendez-vous',
      ]) {
        expect(find.text(libelle), findsOneWidget, reason: libelle);
        expect(tester.widget<Text>(find.text(libelle)).maxLines, 1);
      }
      expect(find.text('Mon journal'), findsNothing);
      expect(find.text('Témoignages'), findsNothing);
      expect(find.text('Chaîne de prière'), findsOneWidget);
      // Doublons retirés, Bible et Messagerie vivent ailleurs.
      expect(find.text('Ma Bible'), findsNothing);
      expect(find.text('Messagerie'), findsNothing);
      expect(find.text('Ouvrir →'), findsNothing);
      await _demonter(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('PROCHAIN CULTE en carte bleue, présence discrète', (
      tester,
    ) async {
      final api = await _connecter(tester);
      api.definirCultes([_culteAvenir]);
      api.definirActivites([]);
      await _pomper(
        tester,
        FideleHomeScreen(maintenant: DateTime(2026, 12, 14)),
        api,
      );
      expect(find.text('PROCHAIN CULTE'), findsOneWidget);
      expect(find.text('Je serai présent'), findsOneWidget);
      expect(find.text('Voir le détail'), findsNothing);
      await _demonter(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('retraits accueil, Quiz et Activités présents', (tester) async {
      final api = await _connecter(tester);
      api.definirCultes([_culteAvenir]);
      api.definirActivites([]);
      // Fenêtre haute : toute la page est construite d'un coup, les
      // sections du bas sont cherchables sans défiler.
      tester.view.physicalSize = const Size(390, 4000);
      await _pomper(
        tester,
        FideleHomeScreen(maintenant: DateTime(2026, 12, 14)),
        api,
      );
      expect(find.text('Mon parcours'), findsNothing);
      expect(find.text('Mon église'), findsNothing);
      expect(find.text('Annonces'), findsNothing);
      expect(find.text('Quiz biblique'), findsOneWidget);
      expect(find.text('Activités'), findsOneWidget);
      expect(find.byType(ExpansionTile), findsNothing);
      await _demonter(tester);
      expect(tester.takeException(), isNull);
    });
  });
}
