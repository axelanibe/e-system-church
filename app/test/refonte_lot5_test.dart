import 'dart:io';

import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/abonnement.dart';
import 'package:esystem_church/models/activites.dart';
import 'package:esystem_church/models/announcement.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/bible.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/contribution.dart';
import 'package:esystem_church/models/cultes.dart';
import 'package:esystem_church/models/fidele.dart';
import 'package:esystem_church/models/finances.dart';
import 'package:esystem_church/models/member.dart';
import 'package:esystem_church/models/membres_complement.dart';
import 'package:esystem_church/models/prieres.dart';
import 'package:esystem_church/models/presences.dart';
import 'package:esystem_church/models/rattachement.dart';
import 'package:esystem_church/models/transfert.dart';
import 'package:esystem_church/screens/liste_notifications_screen.dart';
import 'package:esystem_church/screens/assistant_fidele_screen.dart';
import 'package:esystem_church/screens/fidele_shell.dart';
import 'package:esystem_church/maquette/composants.dart';
import 'package:esystem_church/maquette/menu_maquette.dart';
import 'package:esystem_church/screens/menu_fidele_screen.dart';
import 'package:esystem_church/screens/recherche_globale_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/messagerie_lecture_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:esystem_church/widgets/menu_esc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:esystem_church/utils/plateforme.dart';

import 'faux_api_service.dart';
import 'faux_donnees.dart';

/// Refonte complète, lot 5. Menu complet, notifications, recherche
/// globale, assistant, mère annexe fidèle, à 390 px.
/// Données EXEMPLE uniquement, jamais réelles.
class _ApiLot5 extends FauxApiService {
  bool vide = false;

  @override
  Future<TransfertsResult> getTransferts() async => TransfertsResult(
    aTraiter:
        vide
            ? const []
            : const [
              TransfertMembre(
                id: 't1',
                membreId: 'm1',
                membreNom: 'Awa Exemple',
                ancienMatricule: 'EX-001',
                egliseDepartId: 'annexe-exemple',
                egliseDepartCode: 'ESC-0002',
                egliseDepartNom: 'Annexe Exemple',
                egliseArriveeId: 'mere-exemple',
                egliseArriveeCode: 'ESC-0001',
                egliseArriveeNom: 'Église Exemple Mère',
                status: 'en_attente',
                decisionDepart: 'en_attente',
                decisionArrivee: 'en_attente',
              ),
            ],
    emises: const [],
    recues: const [],
    historique: const [],
  );

  @override
  Future<RattachementsResult> getRattachements() async =>
      const RattachementsResult(recues: [], emises: []);

  @override
  Future<List<DemandeLiaison>> getDemandesLiaison() async =>
      vide
          ? const []
          : const [
            DemandeLiaison(
              id: 'l1',
              status: 'en_attente',
              memberId: 'm2',
              matricule: 'EX-002',
              membreNom: 'Koffi Exemple',
              userId: 'u2',
              userEmail: 'koffi@example.ci',
              userNom: 'Koffi Exemple',
            ),
          ];

  @override
  Future<List<RendezVous>> getRendezVousAdmin({String? statut}) async =>
      const [];

  @override
  Future<List<DemandePriere>> getDemandesPriere({String? statut}) async =>
      vide
          ? const []
          : const [
            DemandePriere(
              id: 'p1',
              demandeurNom: 'Awa Exemple',
              sujet: 'Sujet Exemple',
              statut: 'nouvelle',
            ),
          ];

  @override
  Future<Abonnement> getMonAbonnement() async => Abonnement(
    estAnnexe: false,
    statut: 'actif',
    plan: 'annuel',
    montantFcfa: 200000,
    dateExpiration: DateTime.now().add(const Duration(days: 300)),
    essaiJours: 30,
    lectureSeule: false,
  );

  @override
  Future<List<Culte>> getCultes() async {
    final hier = DateTime.now().subtract(const Duration(days: 1));
    String deux(int v) => v.toString().padLeft(2, '0');
    return [
      Culte(
        id: 'culte-exemple',
        titre: 'Culte Exemple',
        dateHeure: '${hier.year}-${deux(hier.month)}-${deux(hier.day)}T09:00',
        lieu: 'Temple Exemple',
      ),
    ];
  }

  @override
  Future<List<Presence>> getPresences({
    String? culteId,
    String? eventId,
    String? memberId,
  }) async =>
      vide
          ? const [
            Presence(
              id: 'pr1',
              culteId: 'culte-exemple',
              memberId: 'm1',
              statut: 'present',
              mode: 'manuel',
            ),
          ]
          : const [];

  @override
  Future<List<CaisseMouvement>> getCaisseMouvements({String? type}) async =>
      const [];

  @override
  Future<int> getAnnoncesNonLues() async => vide ? 0 : 2;

  @override
  Future<List<Announcement>> getMesAnnonces() async => const [
    Announcement(
      id: 'a1',
      title: 'Annonce Exemple',
      body: 'Corps Exemple.',
      broadcast: false,
    ),
  ];

  @override
  Future<List<Activite>> getMesActivites() async => const [
    Activite(
      id: 'act1',
      titre: 'Activité Exemple',
      dateHeure: '2027-01-16T09:00',
      lieu: 'Parc Exemple',
      statut: 'publié',
    ),
  ];

  @override
  Future<MemberPage> getMembers({
    String? q,
    String? department,
    String? status,
    int? limit,
    int? offset,
    String? createdFrom,
    String? createdTo,
  }) async {
    final tous = [
      for (var i = 0; i < 25; i++)
        Member(
          id: 'm$i',
          matricule: 'EX-${i.toString().padLeft(3, '0')}',
          fullName: 'Membre Exemple $i',
          department: 'Louange Exemple',
          status: 'actif',
        ),
    ];
    final debut = (offset ?? 0).clamp(0, tous.length);
    final fin =
        limit == null ? tous.length : (debut + limit).clamp(0, tous.length);
    return MemberPage(total: tous.length, membres: tous.sublist(debut, fin));
  }

  @override
  Future<List<Departement>> getDepartements() async => const [
    Departement(
      id: 'd1',
      nom: 'Louange Exemple',
      description: 'Département Exemple',
    ),
  ];

  @override
  Future<ContributionPage> getContributions({
    String? type,
    String? status,
    String? from,
    String? to,
    bool toutesPages = false,
  }) async => const ContributionPage(
    contributions: [
      Contribution(
        id: 'c1',
        type: 'cotisation',
        amountFcfa: 5000,
        paymentMethod: 'especes',
        status: 'confirme',
        membreNom: 'Membre Exemple 0',
        recuNumero: 'REC-EXEMPLE',
      ),
    ],
    totaux: {},
  );

  @override
  Future<List<ResultatRechercheBible>> rechercherBible(
    String terme, {
    String version = 'lsg1910',
  }) async => const [
    ResultatRechercheBible(
      livre: 'Jean',
      code: 'JHN',
      chapitre: 1,
      verset: 1,
      texte: 'Texte Exemple du verset.',
    ),
  ];
}

class _EtatLot5 extends AppState {
  _EtatLot5(
    this._api, {
    required this.eglise,
    this.admin = true,
    this.membre = false,
    this.utilisateur,
  });

  final ApiService _api;
  final Church eglise;
  final bool admin;
  final bool membre;
  final AppUser? utilisateur;

  @override
  ApiService get api => _api;

  @override
  Church? get church => eglise;

  @override
  AppUser? get user => utilisateur;

  @override
  String get roleLabel => admin ? 'Admin d’église' : 'Membre';

  @override
  bool get isAdmin => admin;

  @override
  bool get isMembre => membre;

  @override
  bool get canManageMembers => admin;

  @override
  bool get canReadFinances => admin;

  @override
  bool get canManageFinances => admin;
}

const _mere = Church(
  id: 'mere-exemple',
  code: 'ESC-0001',
  name: 'Église Exemple Mère Au Nom Très Long',
  city: 'Abidjan',
  status: 'active',
);

const _annexe = Church(
  id: 'annexe-exemple',
  code: 'ESC-0002',
  name: 'Annexe Exemple',
  parentChurchId: 'mere-exemple',
  city: 'Abidjan',
  status: 'active',
);

Future<_ApiLot5> _apiConnectee(WidgetTester tester, String email) async {
  final api = _ApiLot5();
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
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(theme: AppTheme.theme, home: ecran),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

List<String> _titresMenu(WidgetTester tester) {
  final maquette = [
    ...tester
        .widgetList<LigneMenuExactEsc>(find.byType(LigneMenuExactEsc))
        .map((e) => e.titre),
    ...tester
        .widgetList<MaquetteLigneMenu>(find.byType(MaquetteLigneMenu))
        .map((e) => e.titre),
  ];
  if (maquette.isNotEmpty) return maquette;
  final groupes =
      tester
          .widgetList<GroupeMenuEsc>(find.byType(GroupeMenuEsc))
          .expand((g) => g.entrees)
          .map((e) => e.titre)
          .toList();
  if (groupes.isNotEmpty) return groupes;
  return tester
      .widgetList<Text>(find.byType(Text))
      .map((e) => e.data ?? '')
      .where((t) => t.isNotEmpty)
      .toList();
}

void main() {
  setUp(() => androidSansAchatForcePourTest = false);
  tearDown(() => androidSansAchatForcePourTest = null);
  setUp(() => MessagerieLectureService.instance.reinitialiserPourTests());

  group('Menu complet mère à 390 px', () {
    testWidgets('groupes, entrées uniques, aucun doublon onglet', (
      tester,
    ) async {
      final api = await _apiConnectee(tester, DemoAccounts.adminEmail);
      await _pomper(
        tester,
        const Scaffold(body: MaquetteMenu()),
        _EtatLot5(api, eglise: _mere),
        hauteur: 4200,
      );
      // Recherche globale unique, au Menu.
      expect(find.text('Rechercher'), findsOneWidget);
      expect(find.text('Menu'), findsOneWidget);
      expect(find.text('Mon église'), findsOneWidget);
      expect(find.text('Gouvernance'), findsOneWidget);
      for (final groupe in ['Vie de l’église', 'Compte']) {
        expect(find.text(groupe), findsOneWidget);
      }
      final titres = _titresMenu(tester);
      expect(titres.toSet().length, titres.length, reason: '$titres');
      for (final attendu in [
        'Conseil',
        'Mes annexes',
        'Passer sous tutelle',
        'Patrimoine',
        'Prière',
        'Assistant',
        'Paramètres',
        'Mon abonnement',
      ]) {
        expect(titres, contains(attendu));
      }
      for (final absent in [
        'Départements',
        'Enfants et jeunesse',
        'Rapports de culte',
        'Campagnes de collecte',
        'Médias et bibliothèque',
        'Accueil',
        'Bible',
        'Cultes',
        'Finances',
        'Mon église mère',
        'Membres',
        'Se déconnecter',
        'À traiter',
        'À propos',
        'Messages admin',
        'Serviteurs',
      ]) {
        expect(titres, isNot(contains(absent)));
      }
      // Aucun compteur Menu, notifications sur la cloche seulement.
      expect(find.text('4'), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('aucune double recherche, aucune carte raccourci', (
      tester,
    ) async {
      final api = await _apiConnectee(tester, DemoAccounts.adminEmail);
      await _pomper(
        tester,
        const Scaffold(body: MaquetteMenu()),
        _EtatLot5(api, eglise: _mere),
      );
      // Une seule recherche, aucune double.
      expect(find.text('Rechercher'), findsOneWidget);
      expect(find.text('Raccourcis'), findsNothing);
      expect(find.text('Gouvernance'), findsWidgets);
      expect(find.text('Voir tout (4)'), findsNothing);
      expect(find.text('Voir tout (8)'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Menu annexe à 390 px', () {
    testWidgets('Tutelle autonome, aucune annexe ni regard mère', (
      tester,
    ) async {
      final api = await _apiConnectee(tester, DemoAccounts.adminEmail);
      await _pomper(
        tester,
        const Scaffold(body: MaquetteMenu()),
        _EtatLot5(api, eglise: _annexe),
        hauteur: 4200,
      );
      final titres = _titresMenu(tester);
      expect(titres, isNot(contains('Mon église mère')));
      expect(titres, isNot(contains('Mes annexes')));
      expect(titres, isNot(contains('Passer sous tutelle')));
      expect(find.text('Annexe'), findsNothing);
      // Titre seul au Menu, aucun sous-titre.
      expect(find.text('Lecture seule, aucune bascule possible'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Menu fidèle à 390 px', () {
    testWidgets('Vie de l’église, Mon espace, aucun admin', (tester) async {
      final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
      await _pomper(
        tester,
        const Scaffold(body: MenuFideleScreen()),
        _EtatLot5(
          api,
          eglise: _mere,
          admin: false,
          membre: true,
          utilisateur: const AppUser(
            id: 'fidele-exemple',
            fullName: 'Awa Exemple',
            email: 'awa@example.ci',
          ),
        ),
        hauteur: 4200,
      );
      expect(find.text('Rechercher'), findsOneWidget);
      for (final groupe in ['Vie de l’église', 'Mon espace']) {
        expect(find.text(groupe), findsOneWidget);
      }
      final titres = _titresMenu(tester);
      expect(titres.toSet().length, titres.length, reason: '$titres');
      for (final attendu in [
        'Mon église',
        'Ma cellule',
        'Prière',
        'Témoignages',
        'Calendrier',
        'Offrir l’abonnement',
        'Assistant',
        'Paramètres',
      ]) {
        expect(titres, contains(attendu));
      }
      for (final attendu in [
        'Notes',
        'Chaîne de prière',
        'Quiz biblique',
        'Ma carte',
        'Mes cotisations',
        'Se déconnecter',
      ]) {
        expect(titres, isNot(contains(attendu)));
      }
      expect(find.text('Se déconnecter'), findsNothing);
      for (final attendu in <String>[]) {
        expect(titres, contains(attendu));
      }
      for (final absent in [
        'Prendre rendez-vous',
        'Gouvernance',
        'Mes annexes',
        'Membres',
        'Bible',
        'Carte',
        'Clavardage',
        'Abonnement',
        'À traiter',
        'À propos',
        'Transparence financière',
      ]) {
        expect(titres, isNot(contains(absent)));
      }
      expect(find.text('2'), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Notifications', () {
    testWidgets('admin, éléments réels et compteur', (tester) async {
      final api = await _apiConnectee(tester, DemoAccounts.adminEmail);
      await _pomper(
        tester,
        const ListeNotificationsScreen(),
        _EtatLot5(api, eglise: _mere),
        hauteur: 1600,
      );
      expect(find.text('Transfert de Awa Exemple'), findsOneWidget);
      expect(find.text('Liaison de Koffi Exemple'), findsOneWidget);
      expect(find.text('Prière de Awa Exemple'), findsOneWidget);
      expect(find.text('Présences à saisir'), findsOneWidget);
      expect(find.text('Aucune notification'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('état vide honnête', (tester) async {
      final api = await _apiConnectee(tester, DemoAccounts.adminEmail);
      api.vide = true;
      await _pomper(
        tester,
        const ListeNotificationsScreen(),
        _EtatLot5(api, eglise: _mere),
      );
      expect(find.text('Aucune notification'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('fidèle, cloche ouvre Notifications avec pastille', (
      tester,
    ) async {
      final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
      await _pomper(
        tester,
        const FideleShell(),
        _EtatLot5(
          api,
          eglise: _mere,
          admin: false,
          membre: true,
          utilisateur: const AppUser(
            id: 'fidele-exemple',
            fullName: 'Awa Exemple',
            email: 'awa@example.ci',
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byTooltip('Notifications'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(ListeNotificationsScreen), findsOneWidget);
      expect(find.text('Annonces non lues'), findsOneWidget);
      expect(find.text('2 annonces non lues.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Recherche globale', () {
    testWidgets('admin groupée, pagination membres honnête', (tester) async {
      final api = await _apiConnectee(tester, DemoAccounts.adminEmail);
      await _pomper(
        tester,
        const RechercheGlobaleScreen(),
        _EtatLot5(api, eglise: _mere),
        hauteur: 2400,
      );
      await tester.enterText(find.byType(TextField), 'exemple');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      for (final groupe in ['Membres', 'Départements', 'Cultes', 'Finances']) {
        expect(find.text(groupe), findsOneWidget);
      }
      expect(find.text('20 sur 25 membres affichés.'), findsOneWidget);
      await tester.tap(find.text('Voir plus de membres'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('25 sur 25 membres affichés.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('fidèle limitée, Bible activités annonces, assistant', (
      tester,
    ) async {
      final api = await _apiConnectee(tester, DemoAccounts.membreEmail);
      await _pomper(
        tester,
        const RechercheGlobaleScreen(),
        _EtatLot5(api, eglise: _mere, admin: false, membre: true),
        hauteur: 1800,
      );
      await tester.enterText(find.byType(TextField), 'exemple');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      for (final groupe in ['Bible', 'Activités', 'Annonces']) {
        expect(find.text(groupe), findsOneWidget);
      }
      for (final absent in ['Membres', 'Finances', 'Départements']) {
        expect(find.text(absent), findsNothing);
      }
      await tester.enterText(find.byType(TextField), 'assistant');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Assistant'), findsWidgets);
      await tester.ensureVisible(find.text('Assistant').last);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Assistant').last);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(AssistantFideleScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Assistant ESC', () {
    testWidgets('admin, suggestions du rôle, aucun flottant', (tester) async {
      final api = await _apiConnectee(tester, DemoAccounts.adminEmail);
      await _pomper(
        tester,
        const AssistantFideleScreen(),
        _EtatLot5(api, eglise: _mere),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Assistant'), findsOneWidget);
      expect(find.text('Réponses automatiques'), findsOneWidget);
      expect(find.text('Quelles sont mes notifications ?'), findsOneWidget);
      expect(find.text('Comment avoir ma carte de membre ?'), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
      await tester.tap(find.text('Quelles sont mes notifications ?'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Voir mes notifications'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Retraits de navigation', () {
    test('écrans retirés débranchés, impression revenue au lot 6', () {
      final fichiers = {
        'lib/maquette/menu_maquette.dart': [
          'RapportsCulteActiviteScreen',
          'DepartementsScreen',
        ],
        'lib/screens/finances_screen.dart': ['CampagnesScreen'],
        'lib/screens/cultes_screen.dart': ['MediasScreen'],
        'lib/screens/pastoral_screen.dart': ['EvenementsVieScreen'],
        'lib/screens/settings_screen.dart': [
          'ConsultationsScreen',
          'QualiteBasculeScreen',
        ],
        'lib/screens/parametres_fidele_screen.dart': ['ConsultationsScreen'],
      };
      fichiers.forEach((chemin, interdits) {
        final contenu = File(chemin).readAsStringSync();
        for (final interdit in interdits) {
          expect(contenu, isNot(contains(interdit)), reason: chemin);
        }
      });
    });
  });
}
