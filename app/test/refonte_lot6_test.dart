import 'dart:io';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/activites.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/bible.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/fidele.dart';
import 'package:esystem_church/models/finances.dart';
import 'package:esystem_church/models/messagerie.dart';
import 'package:esystem_church/models/temoignage.dart';
import 'package:esystem_church/models/us_restantes.dart';
import 'package:esystem_church/screens/bible_fidele_screen.dart';
import 'package:esystem_church/screens/camps_fidele_screen.dart';
import 'package:esystem_church/screens/carte_fidele_screen.dart';
import 'package:esystem_church/screens/cartes_membres_screen.dart';
import 'package:esystem_church/screens/chaine_priere_screen.dart';
import 'package:esystem_church/screens/cotisations_screen.dart';
import 'package:esystem_church/screens/fidele_shell.dart';
import 'package:esystem_church/screens/journal_screen.dart';
import 'package:esystem_church/screens/menu_fidele_screen.dart';
import 'package:esystem_church/screens/messagerie_liste_screen.dart';
import 'package:esystem_church/screens/notes_predication_screen.dart';
import 'package:esystem_church/screens/parametres_fidele_screen.dart';
import 'package:esystem_church/screens/rendez_vous_screen.dart';
import 'package:esystem_church/screens/temoignages_screen.dart';
import 'package:esystem_church/screens/transparence_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/lecture_audio_bible.dart';
import 'package:esystem_church/services/messagerie_lecture_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:esystem_church/utils/plateforme.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Refonte complète, lot 6. Fidèle complet à 390 px.
/// Données EXEMPLE uniquement, jamais réelles.
class _ApiLot6 extends FauxApiService {
  bool cotisationConfiguree = false;

  @override
  Future<MaCotisation> getMaCotisation() async =>
      cotisationConfiguree
          ? const MaCotisation(
            configuree: true,
            actif: true,
            montantFcfa: 1000,
            periodicite: 'mensuelle',
            resteFcfa: 1000,
            statut: 'impayee',
          )
          : super.getMaCotisation();
  @override
  Future<List<VersionBible>> getVersionsBible() async => const [
    VersionBible(
      id: 'lsg1910',
      nom: 'Louis Segond 1910',
      langue: 'fr',
      livres: 2,
      versets: 6,
    ),
    VersionBible(
      id: 'kjv',
      nom: 'King James Version',
      langue: 'en',
      livres: 2,
      versets: 6,
    ),
  ];

  @override
  Future<List<LivreBible>> getLivresBible({String version = 'lsg1910'}) async =>
      [
        LivreBible(
          code: 'GEN',
          nom: version == 'kjv' ? 'Genesis' : 'Genèse',
          testament: 'ancien',
          chapitres: 2,
        ),
        const LivreBible(
          code: 'PSA',
          nom: 'Psaumes',
          testament: 'ancien',
          chapitres: 2,
        ),
      ];

  @override
  Future<ChapitreBible> getChapitreBible({
    required String code,
    required int chapitre,
    String version = 'lsg1910',
  }) async => ChapitreBible(
    livre: code == 'GEN' ? 'Genèse' : 'Psaumes',
    code: code,
    chapitre: chapitre,
    chapitres: 2,
    versets: const [
      VersetBible(numero: 1, texte: 'Texte Exemple du premier verset.'),
      VersetBible(numero: 2, texte: 'Texte Exemple du second verset.'),
    ],
  );

  @override
  Future<List<ResultatRechercheBible>> rechercherBible(
    String terme, {
    String version = 'lsg1910',
  }) async => const [
    ResultatRechercheBible(
      livre: 'Psaumes',
      code: 'PSA',
      chapitre: 2,
      verset: 2,
      texte: 'Texte Exemple du second verset.',
    ),
  ];

  @override
  Future<List<ConversationMessagerie>> getConversationsMessagerie() async => [
    ConversationMessagerie(
      id: 'conv-exemple',
      type: 'directe',
      title: 'Awa Exemple Au Nom Très Long',
      lastMessageAt: DateTime(2026, 12, 12, 10),
    ),
  ];

  @override
  Future<List<MessageMessagerie>> getMessagesConversation(
    String conversationId, {
    int limit = 100,
    int offset = 0,
  }) async => [
    MessageMessagerie(
      id: 'msg-exemple',
      conversationId: conversationId,
      senderId: 'autre-exemple',
      content: 'Bonjour Exemple',
      createdAt: DateTime(2026, 12, 12, 10),
    ),
  ];

  @override
  Future<List<RendezVous>> getMesRendezVous() async => const [
    RendezVous(
      id: 'rdv-exemple',
      dateSouhaitee: '2026-12-20',
      creneau: 'Matin Exemple',
      motif: 'Entretien Exemple',
      statut: 'confirme',
    ),
  ];

  @override
  Future<List<Activite>> getMesActivites() async => const [
    Activite(
      id: 'camp-exemple',
      titre: 'Camp Exemple',
      description: 'Camp de prière Exemple',
      dateHeure: '2027-01-10T09:00',
      lieu: 'Lieu Exemple',
      statut: 'publié',
    ),
    Activite(
      id: 'culte-exemple',
      titre: 'Culte Exemple',
      dateHeure: '2027-01-11T09:00',
      statut: 'publié',
    ),
  ];

  @override
  Future<TemoignagesPageData> getTemoignages() async =>
      const TemoignagesPageData(
        fil: [
          Temoignage(
            id: 'tem-exemple',
            auteurNom: 'Awa Exemple',
            texte: 'Témoignage Exemple',
            typeMedia: 'audio',
            statut: 'approuve',
          ),
        ],
      );

  @override
  Future<Transparence> getTransparence({String? periode}) async =>
      const Transparence(
        eglise: 'Église Exemple',
        periode: '2026-12',
        totauxParType: [
          TotalParType(type: 'cotisation', totalFcfa: 100000, nombre: 2),
        ],
        depensesParPoste: [
          DepenseParPoste(poste: 'Loyer Exemple', totalFcfa: 40000),
        ],
        totalRecettesFcfa: 100000,
        totalDepensesFcfa: 40000,
        soldeFcfa: 60000,
      );
}

class _AudioFaux implements LecteurAudioBible {
  final List<String> textes = [];
  void Function()? onFin;
  bool arrete = false;

  @override
  Future<void> parler(
    String texte, {
    required String langue,
    required void Function() onFin,
    double vitesse = 1,
  }) async {
    textes.add('$langue $texte');
    this.onFin = onFin;
  }

  @override
  Future<void> arreter() async {
    arrete = true;
    // TTS réel : l'arrêt peut déclencher le rappel de fin.
    onFin?.call();
  }
}

class _StockageFaux {
  final Map<String, String> valeurs = {};

  Future<Object?> handler(MethodCall appel) async {
    final args = appel.arguments as Map?;
    final cle = args?['key'] as String?;
    switch (appel.method) {
      case 'read':
        return valeurs[cle];
      case 'write':
        valeurs[cle!] = args!['value'] as String;
        return null;
      case 'delete':
        valeurs.remove(cle);
        return null;
      case 'deleteAll':
        valeurs.clear();
        return null;
      case 'readAll':
        return Map<String, String>.from(valeurs);
      case 'containsKey':
        return valeurs.containsKey(cle);
      default:
        return null;
    }
  }
}

class _EtatLot6 extends AppState {
  _EtatLot6(this._api, {this.admin = false});

  final ApiService _api;
  final bool admin;

  @override
  ApiService get api => _api;

  @override
  Church? get church => _eglise;

  @override
  AppUser? get user => const AppUser(
    id: 'fidele-exemple',
    email: 'fidele@example.ci',
    fullName: 'Fidèle Exemple Au Nom Très Long',
  );

  @override
  bool get isAdmin => admin;

  @override
  bool get isMembre => !admin;

  @override
  bool get canManageMembers => admin;
}

const _eglise = Church(
  id: 'eglise-exemple',
  code: 'ESC-0001',
  name: 'Église Exemple',
  city: 'Abidjan',
  status: 'active',
);

Future<_ApiLot6> _apiConnectee(WidgetTester tester, String email) async {
  final api = _ApiLot6();
  await tester.runAsync(
    () => api.login(identifiant: email, password: DemoAccounts.password),
  );
  return api;
}

Future<void> _pomper(
  WidgetTester tester,
  Widget ecran,
  AppState etat, {
  double hauteur = 844,
  PreferencesLocales? preferences,
}) async {
  tester.view.physicalSize = Size(390, hauteur);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: etat),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: preferences ?? PreferencesLocales(),
        ),
      ],
      child: MaterialApp(theme: AppTheme.theme, home: ecran),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

void _sansFlottant(WidgetTester tester) {
  expect(find.byType(FloatingActionButton), findsNothing);
  expect(tester.takeException(), isNull);
}

void main() {
  setUp(() => androidSansAchatForcePourTest = false);
  tearDown(() => androidSansAchatForcePourTest = null);
  const canal = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  late _StockageFaux stockage;

  setUp(() {
    MessagerieLectureService.instance.reinitialiserPourTests();
    stockage = _StockageFaux();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, stockage.handler);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, null);
  });

  group('Bible fidèle à 390 px', () {
    testWidgets('audio un bouton, suivi verset, favori local', (tester) async {
      final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
      final audio = _AudioFaux();
      await _pomper(
        tester,
        Scaffold(body: BibleFideleScreen(lecteurAudio: audio)),
        _EtatLot6(api),
        hauteur: 2400,
      );
      expect(find.text('Bible'), findsNothing);
      expect(find.byKey(const Key('selecteur-livre')), findsOneWidget);
      expect(find.text('Écouter'), findsOneWidget);
      expect(find.text('Pause'), findsNothing);
      expect(find.byKey(const Key('outil-bible-ecouter')), findsNothing);
      expect(find.byKey(const Key('audio-flottant-bible')), findsOneWidget);
      await tester.tap(find.byKey(const Key('bouton-audio-bible')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Pause'), findsOneWidget);
      expect(find.text('Verset 1 sur 2'), findsOneWidget);
      expect(audio.textes.single, contains('fr-FR'));
      // Pause immédiate, rappel de fin d'arrêt ignoré, reprise même verset.
      await tester.tap(find.byKey(const Key('bouton-audio-bible')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Reprendre'), findsOneWidget);
      expect(find.text('Verset 1 sur 2'), findsOneWidget);
      expect(audio.textes, hasLength(1));
      await tester.tap(find.byKey(const Key('bouton-audio-bible')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Pause'), findsOneWidget);
      expect(audio.textes, hasLength(2));
      expect(audio.textes[1], audio.textes[0]);
      audio.onFin?.call();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Verset 2 sur 2'), findsOneWidget);
      await tester.tap(find.byKey(const Key('bouton-audio-bible')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Reprendre'), findsOneWidget);
      await tester.tap(find.byKey(const Key('arreter-audio-bible')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(audio.arrete, isTrue);
      final verset = find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText().contains('premier verset'),
      );
      await tester.tap(verset);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Ajouter aux favoris'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining(':1'), findsWidgets);
      _sansFlottant(tester);
    });

    testWidgets('recherche positionne au chapitre et au verset', (
      tester,
    ) async {
      final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
      await _pomper(
        tester,
        const Scaffold(
          body: BibleFideleScreen(
            codeInitial: 'PSA',
            chapitreInitial: 2,
            versetInitial: 2,
          ),
        ),
        _EtatLot6(api),
        hauteur: 1600,
      );
      expect(find.text('Louis Segond 1910'), findsOneWidget);
      _sansFlottant(tester);
    });
  });

  group('Carte fidèle à 390 px', () {
    testWidgets('recto verso plein écran, aucun blocage', (tester) async {
      final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
      await _pomper(
        tester,
        const Scaffold(body: CarteFideleScreen()),
        _EtatLot6(api),
        hauteur: 1600,
      );
      expect(find.text('Carte'), findsWidgets);
      // Recto bleu profond, carte affichée sans blocage ni paiement.
      expect(find.byKey(const Key('carte-retournement')), findsOneWidget);
      expect(find.byKey(const Key('carte-recto-bleu-profond')), findsOneWidget);
      expect(find.text('Carte de membre'), findsOneWidget);
      expect(find.text('Retourner'), findsOneWidget);
      expect(find.text('Scanner'), findsOneWidget);
      expect(find.text('Partager'), findsOneWidget);
      expect(find.text('Imprimer'), findsOneWidget);
      await tester.tap(find.text('Retourner'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('carte-verso-coordonnees')), findsWidgets);
      expect(find.text('Carte de membre'), findsWidgets);
      expect(find.text('Adresse'), findsWidgets);
      expect(find.text('Matricule'), findsWidgets);
      _sansFlottant(tester);
    });

    testWidgets('impression dans entrée séparée Membres, cartes', (
      tester,
    ) async {
      final api = await _apiConnectee(tester, DemoAccounts.adminEmail);
      await _pomper(
        tester,
        const CartesMembresScreen(),
        _EtatLot6(api, admin: true),
        hauteur: 1600,
      );
      expect(find.text('Cartes et impression'), findsOneWidget);
      expect(find.byTooltip('Imprimer'), findsOneWidget);
      expect(find.byTooltip('Options, Membres, impression'), findsOneWidget);
      _sansFlottant(tester);
      final sources = Directory('lib').listSync(recursive: true);
      var endroits = 0;
      for (final entree in sources) {
        if (entree is File && entree.path.endsWith('.dart')) {
          if (entree.readAsStringSync().contains('ImpressionCartesScreen(') &&
              !entree.path.endsWith('impression_cartes_screen.dart')) {
            endroits++;
            expect(entree.path, endsWith('cartes_membres_screen.dart'));
          }
        }
      }
      expect(endroits, 1);
    });
  });

  group('Clavardage fidèle à 390 px', () {
    testWidgets('liste plate, plus gris, fil église, envoi', (tester) async {
      final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
      await _pomper(
        tester,
        const Scaffold(
          body: MessagerieListeScreen(sansAppBar: true, avecFilEglise: true),
        ),
        _EtatLot6(api),
        hauteur: 1200,
      );
      expect(find.text('Clavardage'), findsOneWidget);
      expect(find.byTooltip('Nouveau message'), findsOneWidget);
      expect(find.text('Mon église'), findsOneWidget);
      expect(find.text('Awa Exemple Au Nom Très Long'), findsOneWidget);
      await tester.ensureVisible(find.text('Bonjour Exemple'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Bonjour Exemple'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Bonjour Exemple'), findsOneWidget);
      expect(find.byTooltip('Plus d’actions'), findsOneWidget);
      expect(find.byTooltip('Envoyer'), findsOneWidget);
      _sansFlottant(tester);
    });
  });

  group('Menu fidèle écrans principaux à 390 px', () {
    testWidgets('cotisation non configurée, aucun Payer', (tester) async {
      final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
      await _pomper(tester, const CotisationsScreen(), _EtatLot6(api));
      expect(find.text('Ma cotisation'), findsOneWidget);
      expect(find.text('Cotisation non configurée'), findsOneWidget);
      expect(find.text('Payer'), findsNothing);
      expect(find.text('Historique'), findsOneWidget);
      expect(find.textContaining('Historique ('), findsNothing);
      _sansFlottant(tester);
    });

    testWidgets('cotisations configurée, moyens réels, reçus', (tester) async {
      final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
      api.cotisationConfiguree = true;
      await _pomper(tester, const CotisationsScreen(), _EtatLot6(api));
      expect(find.text('Total cotisé'), findsOneWidget);
      expect(find.text('Payer'), findsOneWidget);
      await tester.tap(find.text('Payer'));
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.text('Wave'), findsOneWidget);
      _sansFlottant(tester);
    });

    testWidgets('journal, plus gris, catégories, édition directe', (
      tester,
    ) async {
      final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
      await _pomper(tester, const JournalScreen(), _EtatLot6(api));
      expect(find.text('Journal'), findsOneWidget);
      expect(find.text('Nouvelle entrée'), findsOneWidget);
      expect(find.text('Aucune entrée.'), findsOneWidget);
      expect(find.textContaining('JSON'), findsNothing);
      await tester.tap(find.byTooltip('Plus d’actions'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Sauvegarder mes notes'), findsOneWidget);
      expect(find.text('Restaurer mes notes'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Nouvelle entrée'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Nouvelle note'), findsOneWidget);
      expect(find.text('Enregistrer'), findsOneWidget);
      _sansFlottant(tester);
    });

    testWidgets('notes journal, en-tête unique, sermon vivant', (tester) async {
      final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
      await _pomper(
        tester,
        const NotesPredicationScreen(),
        _EtatLot6(api),
        hauteur: 1600,
      );
      expect(find.byType(AppBar), findsOneWidget);
      expect(find.text('Journal'), findsOneWidget);
      expect(find.text('Sermon vivant'), findsOneWidget);
      // Titre Notes non doublé, onglet seul.
      expect(find.text('Notes'), findsOneWidget);
      // Cartes pliables, boutons proportionnés une rangée.
      expect(find.text('Versets'), findsOneWidget);
      expect(find.text('Décisions'), findsOneWidget);
      expect(find.text('Prières'), findsOneWidget);
      expect(find.text('Actions'), findsOneWidget);
      expect(find.text('Dictée'), findsOneWidget);
      expect(find.text('Cellule'), findsOneWidget);
      expect(find.text('Enregistrer'), findsOneWidget);
      await tester.tap(find.text('Décisions'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Journal'));
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsOneWidget);
      expect(find.text('Journal'), findsOneWidget);
      expect(find.text('Nouvelle entrée'), findsOneWidget);
      expect(find.textContaining('JSON'), findsNothing);
      await tester.tap(find.byTooltip('Plus d’actions'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Sauvegarder mes notes'), findsOneWidget);
      expect(find.text('Restaurer mes notes'), findsOneWidget);
      _sansFlottant(tester);
    });

    testWidgets('témoignages, deux onglets, audio gardé', (tester) async {
      final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
      await _pomper(tester, const TemoignagesScreen(), _EtatLot6(api));
      expect(find.text('Enregistrer'), findsWidgets);
      expect(find.text('Demandes'), findsWidgets);
      await tester.tap(find.text('Demandes').first);
      await tester.pumpAndSettle();
      expect(find.text('Awa Exemple'), findsWidgets);
      _sansFlottant(tester);
    });

    testWidgets('rendez-vous, liste et statut réel', (tester) async {
      final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
      await _pomper(
        tester,
        const RendezVousScreen(),
        _EtatLot6(api),
        hauteur: 1600,
      );
      expect(find.text('Mes rendez-vous'), findsOneWidget);
      expect(find.textContaining('Confirmé'), findsOneWidget);
      // Formulaire replié, Envoyer seulement après ouverture.
      expect(find.text('Envoyer la demande'), findsNothing);
      expect(find.text('Nouveau rendez-vous'), findsOneWidget);
      await tester.tap(find.text('Nouveau rendez-vous'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Envoyer la demande'), findsOneWidget);
      expect(find.text('Nouveau rendez-vous'), findsNothing);
      _sansFlottant(tester);
    });

    testWidgets('camps réels, inscription existante', (tester) async {
      final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
      await _pomper(tester, const CampsFideleScreen(), _EtatLot6(api));
      expect(find.text('Camp Exemple'), findsOneWidget);
      expect(find.text('Culte Exemple'), findsNothing);
      expect(find.text('Je serai présent'), findsOneWidget);
      _sansFlottant(tester);
    });

    testWidgets('transparence, chiffres globaux seulement', (tester) async {
      final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
      await _pomper(
        tester,
        const TransparenceScreen(),
        _EtatLot6(api),
        hauteur: 1600,
      );
      expect(find.textContaining('100'), findsWidgets);
      expect(find.text('Cotisation'), findsOneWidget);
      _sansFlottant(tester);
    });

    testWidgets('chaîne de prière et sujet privé', (tester) async {
      final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
      await _pomper(
        tester,
        const ChainePriereScreen(),
        _EtatLot6(api),
        hauteur: 2400,
      );
      expect(find.text('Chaîne de prière'), findsWidgets);
      expect(find.text('Sujet de prière'), findsWidgets);
      _sansFlottant(tester);
    });

    testWidgets('profil honnête, langue, taille texte', (tester) async {
      final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
      await _pomper(
        tester,
        const ParametresFideleScreen(),
        _EtatLot6(api),
        hauteur: 1600,
      );
      expect(find.text('Paramètres'), findsWidgets);
      expect(find.text('Verrouillage de sécurité'), findsOneWidget);
      expect(find.text('Double authentification'), findsOneWidget);
      expect(find.text('Rôles et responsables'), findsNothing);
      expect(find.text('Carte de paiement'), findsOneWidget);
      expect(find.text('Sauvegarde'), findsOneWidget);
      expect(find.text('Supprimer mon compte'), findsOneWidget);
      expect(find.text('À propos'), findsOneWidget);
      expect(find.text('Modifier mon profil'), findsNothing);
      _sansFlottant(tester);
    });
  });

  group('Onglets fidèle à 390 px', () {
    for (final (onglet, titre) in [
      (1, 'LIVRE'),
      (2, 'Carte'),
      (3, 'Clavardage'),
      (4, 'Mon espace'),
    ]) {
      testWidgets('onglet $titre, aucun flottant, aucun accès admin', (
        tester,
      ) async {
        final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
        await _pomper(
          tester,
          FideleShell(ongletInitial: onglet),
          _EtatLot6(api),
          hauteur: 1600,
        );
        expect(find.text(titre), findsWidgets);
        expect(find.text('Membres'), findsNothing);
        expect(find.text('Finances'), findsNothing);
        _sansFlottant(tester);
      });
    }

    testWidgets('menu fidèle sans entrée admin', (tester) async {
      final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
      await _pomper(
        tester,
        const Scaffold(body: MenuFideleScreen()),
        _EtatLot6(api),
        hauteur: 2400,
      );
      expect(find.text('Mon église'), findsWidgets);
      expect(find.text('Mes camps'), findsNothing);
      expect(find.text('Transparence financière'), findsNothing);
      // Prière est une entrée du Menu actuel, une seule fois.
      expect(find.text('Prière'), findsOneWidget);
      expect(find.text('Membres'), findsNothing);
      _sansFlottant(tester);
    });
  });
}
