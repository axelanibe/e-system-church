import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/maquette/bouton_flottant_maquette.dart';
import 'package:esystem_church/models/activites.dart';
import 'package:esystem_church/models/attestation.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/cultes.dart';
import 'package:esystem_church/models/ecole_biblique.dart';
import 'package:esystem_church/models/enseignement_audio.dart';
import 'package:esystem_church/models/fidele.dart';
import 'package:esystem_church/models/quiz_biblique.dart';
import 'package:esystem_church/models/temoignage.dart';
import 'package:esystem_church/screens/a_propos_screen.dart';
import 'package:esystem_church/screens/activites_screen.dart';
import 'package:esystem_church/screens/assistant_fidele_screen.dart';
import 'package:esystem_church/screens/calendrier_annuel_screen.dart';
import 'package:esystem_church/screens/camps_fidele_screen.dart';
import 'package:esystem_church/screens/chaine_priere_screen.dart';
import 'package:esystem_church/screens/compte_lot7_screens.dart';
import 'package:esystem_church/screens/concordance_screen.dart';
import 'package:esystem_church/screens/cotisations_screen.dart';
import 'package:esystem_church/screens/creation_temoignage_screen.dart';
import 'package:esystem_church/screens/culte_detail_fidele_screen.dart';
import 'package:esystem_church/screens/deux_fa_screen.dart';
import 'package:esystem_church/screens/dictionnaire_screen.dart';
import 'package:esystem_church/screens/ecole_biblique_screen.dart';
import 'package:esystem_church/screens/enseignements_audio_screen.dart';
import 'package:esystem_church/screens/journal_screen.dart';
import 'package:esystem_church/screens/lecteur_enseignement_screen.dart';
import 'package:esystem_church/screens/lecteur_temoignage_screen.dart';
import 'package:esystem_church/screens/liste_notifications_screen.dart';
import 'package:esystem_church/screens/ma_cellule_transfert_screen.dart';
import 'package:esystem_church/screens/mes_attestations_screen.dart';
import 'package:esystem_church/screens/mes_sanctions_screen.dart';
import 'package:esystem_church/screens/messages_fidele_screen.dart';
import 'package:esystem_church/screens/mon_eglise_screen.dart';
import 'package:esystem_church/screens/notes_predication_screen.dart';
import 'package:esystem_church/screens/offrir_abonnement_screen.dart';
import 'package:esystem_church/screens/parametres_fidele_screen.dart';
import 'package:esystem_church/screens/prieres_screen.dart';
import 'package:esystem_church/screens/quiz_biblique_screen.dart';
import 'package:esystem_church/screens/recherche_globale_screen.dart';
import 'package:esystem_church/screens/rendez_vous_screen.dart';
import 'package:esystem_church/screens/sauvegarde_screen.dart';
import 'package:esystem_church/screens/temoignages_screen.dart';
import 'package:esystem_church/screens/verrouillage_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/services/verrouillage_securite.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/cartes_paiement_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Audit fidèle 16/12, volet B : captures 390 des écrans fidèle
/// sans golden existant et de leurs sous-écrans atteignables.
/// Faux API seulement, données de test clairement fictives
/// (libellés EXEMPLE quand elles sont ajoutées ici).
class _Etat extends AppState {
  _Etat(this._api);

  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  Church? get church => const Church(
    id: 'eglise-test',
    code: 'ESC-0001',
    name: 'Ministère Grâce Divine',
    nomTemple: 'Temple Shalom',
    city: 'Cocody',
    commune: 'Cocody',
    country: 'Côte d’Ivoire',
    phone: '+225 07 00 00 00 00',
    email: 'contact@exemple.ci',
    status: 'active',
    paysIso: 'CI',
    devise: 'FCFA',
  );

  @override
  AppUser? get user => const AppUser(
    id: 'utilisateur-test',
    fullName: 'Awa Koné',
    email: 'awa@test.ci',
  );

  @override
  bool get isAdmin => false;

  @override
  bool get isMembre => true;

  @override
  String? get role => 'membre';
}

/// Le faux API ne garde ni rendez-vous ni attestations du fidèle
/// (listes vides) : on complète ici, en test seulement, avec des
/// données EXEMPLE pour montrer l'écran peuplé.
class _ApiAudit extends FauxApiService {
  @override
  Future<List<RendezVous>> getMesRendezVous() async => const [
    RendezVous(
      id: 'rdv-exemple-1',
      dateSouhaitee: '2026-12-22',
      creneau: 'Matin',
      motif: 'Entretien EXEMPLE',
      statut: 'confirme',
    ),
    RendezVous(
      id: 'rdv-exemple-2',
      dateSouhaitee: '2026-12-29',
      creneau: 'Après-midi',
      motif: 'Visite EXEMPLE',
      statut: 'en_attente',
    ),
  ];

  @override
  Future<List<CreneauPasteur>> getMesCreneaux() async => const [
    CreneauPasteur(id: 'creneau-exemple-1', periode: 'matin', libelle: 'Matin'),
    CreneauPasteur(
      id: 'creneau-exemple-2',
      periode: 'apres-midi',
      libelle: 'Après-midi',
    ),
  ];

  @override
  Future<List<Attestation>> getMesAttestations() async => const [
    Attestation(
      id: 'attestation-exemple-1',
      numero: 'ATT-EXEMPLE-1',
      annee: 2026,
      type: 'don',
      totalFcfa: 50000,
      nbDons: 4,
      statut: 'emise',
    ),
  ];
}

Future<_ApiAudit> _apiMembre(WidgetTester tester) async {
  final api = _ApiAudit();
  await tester.runAsync(
    () => api.login(
      identifiant: DemoAccounts.membreEmail,
      password: DemoAccounts.password,
    ),
  );
  api.enseignementsAudioTest.addAll(const [
    EnseignementAudio(
      id: 'enseignement-exemple-1',
      titre: 'La foi EXEMPLE',
      orateur: 'Pasteur EXEMPLE',
      datePredication: '2026-12-13',
      dureeSecondes: 2520,
      statut: 'publie',
    ),
    EnseignementAudio(
      id: 'enseignement-exemple-2',
      titre: 'La prière EXEMPLE',
      orateur: 'Pasteur EXEMPLE',
      datePredication: '2026-12-06',
      dureeSecondes: 1980,
      statut: 'publie',
    ),
  ]);
  return api;
}

Future<void> _monter(WidgetTester tester, Widget ecran, ApiService api) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: _Etat(api)),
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
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 600)),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _capture(WidgetTester tester, String nom) async {
  expect(tester.takeException(), isNull, reason: nom);
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/audit_fidele_$nom.png'),
  );
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 300));
}

/// Stockage sécurisé en mémoire (Notes, Journal) : une note de
/// prédication et une note de journal EXEMPLE, test seulement.
class _StockageFaux {
  final Map<String, String> valeurs = {
    'journal_notes_utilisateur-test':
        '[{"id":"note-exemple-1","titre":"Note EXEMPLE",'
        '"texte":"Texte EXEMPLE de test.","categorie":"predication",'
        '"created_at":"2026-12-13T10:00:00","updated_at":"2026-12-13T10:00:00"},'
        '{"id":"note-exemple-2","titre":"Journal EXEMPLE",'
        '"texte":"Texte EXEMPLE de test.","categorie":"note",'
        '"created_at":"2026-12-12T10:00:00","updated_at":"2026-12-12T10:00:00"}]',
  };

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

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          _StockageFaux().handler,
        );
  });
  // Écrans fidèle principaux sans golden existant.
  final ecrans = <String, Widget Function()>{
    'notes_sermon_vivant_390': () => const NotesPredicationScreen(),
    'enseignements_390': () => const EnseignementsAudioScreen(),
    'cotisation_390': () => const CotisationsScreen(),
    'rendez_vous_390': () => const RendezVousScreen(),
    'priere_390': () => const PrieresScreen(),
    'chaine_priere_390': () => const ChainePriereScreen(),
    'temoignages_390': () => const TemoignagesScreen(),
    'calendrier_390': () => const CalendrierAnnuelScreen(),
    'ma_cellule_390': () => const MaCelluleScreen(),
    // Le golden lot4_mon_eglise_390 existant est en 390 x 1100 :
    // recapture en 390 x 844 pour uniformiser l'audit.
    'mon_eglise_390': () => const MonEgliseScreen(),
    'parametres_390': () => const ParametresFideleScreen(),
    'assistant_390': () => const AssistantFideleScreen(),
    'offrir_abonnement_390': () => const OffrirAbonnementScreen(),
    // Sous-écrans atteignables depuis l'espace fidèle.
    'culte_detail_390': () => const CulteDetailFideleScreen(
      culte: Culte(
        id: 'culte-exemple',
        titre: 'Culte EXEMPLE',
        dateHeure: '2026-12-20T09:00',
        lieu: 'Temple Shalom',
        orateur: 'Pasteur EXEMPLE',
        theme: 'Thème EXEMPLE',
      ),
    ),
    'activite_detail_390': () => const ActiviteDetailScreen(
      activite: Activite(
        id: 'activite-exemple',
        titre: 'Activité EXEMPLE',
        description: 'Description EXEMPLE',
        dateHeure: '2026-12-26T15:00',
        lieu: 'Temple Shalom',
        responsable: 'Équipe EXEMPLE',
        statut: 'publié',
        visibilite: 'membres',
      ),
    ),
    'lecteur_enseignement_390': () => const LecteurEnseignementScreen(
      enseignement: EnseignementAudio(
        id: 'enseignement-exemple-1',
        titre: 'La foi EXEMPLE',
        orateur: 'Pasteur EXEMPLE',
        datePredication: '2026-12-13',
        dureeSecondes: 2520,
        statut: 'publie',
      ),
      urlAudio: '',
      urlTelechargement: '',
    ),
    'creation_temoignage_390': () => const CreationTemoignageScreen(),
    'lecteur_temoignage_390': () => const LecteurTemoignageScreen(
      temoignage: Temoignage(
        id: 'temoignage-exemple',
        auteurNom: 'Membre EXEMPLE',
        texte: 'Témoignage EXEMPLE, texte de test seulement.',
        typeMedia: 'texte',
        statut: 'approuve',
      ),
      urlMedia: '',
    ),
    'transfert_390': () => const DemanderTransfertScreen(),
    'ecole_biblique_390': () => const EcoleBibliqueScreen(),
    'ecole_cours_detail_390': () => const EcoleCoursDetailScreen(
      cours: CoursEcole(
        id: 'cours-exemple',
        titre: 'Cours EXEMPLE',
        description: 'Description EXEMPLE',
        niveau: 'debutant',
      ),
    ),
    'camps_390': () => const CampsFideleScreen(),
    'journal_390': () => const JournalScreen(),
    'attestations_390': () => const MesAttestationsScreen(),
    'notifications_390': () => const ListeNotificationsScreen(),
    'recherche_390': () => const RechercheGlobaleScreen(),
    'dictionnaire_390': () => const DictionnaireScreen(),
    'concordance_strong_390': () => const ConcordanceScreen(),
    'modifier_profil_390': () => const ModifierProfilScreen(
      user: AppUser(
        id: 'utilisateur-test',
        fullName: 'Awa Koné',
        email: 'awa@test.ci',
      ),
    ),
    'utilisateurs_bloques_390': () => const UtilisateursBloquesScreen(),
    'mes_sanctions_390': () => const MesSanctionsScreen(),
    'message_mon_eglise_390': () => const Scaffold(
      appBar: AppBarMaquette(title: Text('Mon église')),
      body: MessagesFideleScreen(),
    ),
    // Paramètres fidèle, écrans détaillés.
    'parametres_verrouillage_390': () => ecranReglagesVerrouillage(null),
    'parametres_2fa_390': () => const DeuxFaScreen(),
    'parametres_carte_paiement_390': () => const Scaffold(
      backgroundColor: PaletteEsc.surface,
      appBar: AppBarMaquette(title: Text('Carte de paiement')),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(14, 14, 14, 104),
        child: CartesPaiementSection(),
      ),
    ),
    'parametres_sauvegarde_390': () => const SauvegardeScreen(),
    'parametres_a_propos_390': () => const AProposScreen(),
    'parametres_supprimer_compte_390': () => const SupprimerCompteScreen(),
  };

  for (final entree in ecrans.entries) {
    testWidgets('audit fidèle ${entree.key}', (tester) async {
      final api = await _apiMembre(tester);
      await _monter(tester, entree.value(), api);
      await _capture(tester, entree.key);
    });
  }

  testWidgets('audit fidèle quiz_question_390', (tester) async {
    final api = await _apiMembre(tester);
    await _monter(
      tester,
      QuizBibliqueScreen(
        questions: [
          for (var i = 0; i < 5; i++)
            QuestionQuiz(
              reference: const ReferenceQuiz('GEN', 1, 1),
              livre: 'Genèse',
              texteVerset: 'Au commencement, Dieu créa les cieux et la terre.',
              choix: const ['Genèse', 'Exode', 'Lévitique', 'Nombres'],
              indexBonneReponse: 0,
            ),
        ],
      ),
      api,
    );
    await tester.tap(find.text('Commencer'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    await _capture(tester, 'quiz_question_390');
  });
}
