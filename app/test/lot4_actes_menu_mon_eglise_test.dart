import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/maquette/menu_maquette.dart';
import 'package:esystem_church/models/abonnement.dart';
import 'package:esystem_church/models/announcement.dart';
import 'package:esystem_church/models/attestation.dart';
import 'package:esystem_church/models/auth.dart';
import 'package:esystem_church/models/chaine_priere.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/models/fidele.dart';
import 'package:esystem_church/models/finances.dart';
import 'package:esystem_church/models/frequentation.dart';
import 'package:esystem_church/models/identite.dart';
import 'package:esystem_church/models/member.dart';
import 'package:esystem_church/models/parametres.dart';
import 'package:esystem_church/models/pastoral.dart';
import 'package:esystem_church/models/profil.dart';
import 'package:esystem_church/models/rattachement.dart';
import 'package:esystem_church/models/temoignage.dart';
import 'package:esystem_church/models/transfert.dart';
import 'package:esystem_church/screens/attestations_screen.dart';
import 'package:esystem_church/screens/mon_eglise_identite_screen.dart';
import 'package:esystem_church/screens/member_form_screen.dart';
import 'package:esystem_church/screens/mon_eglise_screen.dart';
import 'package:esystem_church/screens/rendez_vous_admin_screen.dart';
import 'package:esystem_church/screens/diffuser_annonce_dialog.dart';
import 'package:esystem_church/screens/identite_institutionnelle_screen.dart';
import 'package:esystem_church/screens/member_detail_screen.dart';
import 'package:esystem_church/screens/pastoral_screen.dart';
import 'package:esystem_church/screens/finances_screen.dart';
import 'package:esystem_church/maquette/composants.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/services/preferences_locales.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

const _mere = Church(
  id: 'mere-exemple',
  code: 'ESC-0001',
  codeFidele: 'ESC-F-EXEMPLE',
  name: 'Ministère Exemple Complet',
  nomTemple: 'Temple Exemple',
  commune: 'Cocody',
  city: 'Cocody',
  paysIso: 'CI',
  country: 'Côte d’Ivoire',
  devise: 'FCFA',
  status: 'active',
  horairesCultes: [
    HoraireCulte(jour: 'Dimanche', heure: '09:00', titre: 'Culte'),
  ],
);

const _annexe = Church(
  id: 'annexe-exemple',
  code: 'ESC-0002',
  codeFidele: 'ESC-F-ANNEXE',
  name: 'Ministère Exemple Annexe',
  nomTemple: 'Temple Annexe',
  commune: 'Yopougon',
  city: 'Yopougon',
  paysIso: 'CI',
  country: 'Côte d’Ivoire',
  devise: 'FCFA',
  parentChurchId: 'mere-exemple',
  status: 'active',
);

class _ApiSansDemande extends _ApiLot4 {
  @override
  Future<RattachementsResult> getRattachements() async =>
      const RattachementsResult(recues: [], emises: []);
}

class _ApiLot4 extends FauxApiService {
  TransfertMembre? transfert;

  @override
  Future<Frequentation> getFrequentation(String memberId) async =>
      const Frequentation(total: 0, presents: 0, items: []);

  @override
  Future<IdentiteInstitutionnelle> getIdentite() async =>
      const IdentiteInstitutionnelle(
        egliseId: 'mere-exemple',
        egliseCode: 'ESC-0001',
        egliseCodeFidele: 'ESC-F-EXEMPLE',
        egliseNom: 'Ministère Exemple Complet',
        statut: 'publié',
        nomOfficiel: 'Ministère Exemple Complet',
        ville: 'Cocody',
        pays: 'Côte d’Ivoire',
      );

  @override
  Future<Map<String, dynamic>> getMembreComplet(String memberId) async => {
    'historique_statuts': [],
    'bapteme': null,
    'departements': [],
    'cellules': [],
    'enfants': [],
    'parents': [],
  };

  @override
  Future<List<AlerteRadar>> getRadarAbsences({int seuil = 3}) async => const [];

  @override
  Future<List<ParcoursNouveau>> getParcoursNouveaux({String? etape}) async =>
      const [];

  @override
  Future<List<VisitePastorale>> getVisitesPastorales({
    String? statut,
    String? type,
  }) async => const [];

  @override
  Future<List<Announcement>> getAnnonces() async => const [];

  @override
  Future<List<Depense>> getDepenses({String? statut}) async => const [];

  @override
  Future<SuiviMensuel> getSuiviMensuel({
    required int annee,
    required int mois,
  }) async => SuiviMensuel(
    annee: annee,
    mois: mois,
    parCategories: const [],
    parPostes: const [],
    totalPrevuFcfa: 0,
    totalReelFcfa: 0,
  );

  @override
  Future<RattachementsResult> getRattachements() async =>
      const RattachementsResult(
        recues: [],
        emises: [
          Rattachement(
            id: 'r1',
            status: 'en_attente',
            egliseId: 'mere-exemple',
            egliseCode: 'ESC-0001',
            egliseNom: 'Ministère Exemple Complet',
          ),
        ],
      );

  @override
  Future<ChainePriereJour> getChainePriere({String? jour}) async =>
      ChainePriereJour(
        jour: '2026-12-15',
        aujourdHui: '2026-12-15',
        heuresCouvertes: 21,
        monMemberId: null,
        creneaux: [
          for (var i = 0; i < 24; i++)
            CreneauPriere(heure: i, memberId: i < 21 ? 'm$i' : null),
        ],
      );

  @override
  Future<TemoignagesPageData> getTemoignages() async =>
      const TemoignagesPageData(
        moderation: [
          Temoignage(id: 't1', texte: 'Exemple', statut: 'en_attente'),
          Temoignage(id: 't2', texte: 'Exemple', statut: 'en_attente'),
        ],
      );

  @override
  Future<List<Attestation>> getAttestations({int? annee, String? type}) async =>
      [
        Attestation(
          id: 'a1',
          numero: 'ACT-001',
          annee: annee ?? 2026,
          type: 'bapteme',
          membreNom: 'Awa Exemple',
          statut: 'emise',
          dateEmission: DateTime(2026, 12, 1),
        ),
        Attestation(
          id: 'a2',
          numero: 'ACT-002',
          annee: annee ?? 2026,
          type: 'naissance',
          membreNom: 'Bébé Exemple',
          statut: 'emise',
          dateEmission: DateTime(2026, 12, 2),
        ),
        Attestation(
          id: 'a3',
          numero: 'ACT-003',
          annee: annee ?? 2026,
          type: 'mariage',
          membreNom: 'Couple Exemple',
          statut: 'emise',
          dateEmission: DateTime(2026, 12, 3),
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
  }) async => const MemberPage(
    total: 1,
    membres: [
      Member(
        id: 'm1',
        matricule: 'EX-001',
        fullName: 'Couple Exemple',
        status: 'actif',
      ),
    ],
  );

  @override
  Future<List<Accompagnement>> getAccompagnements({
    String? type,
    String? statut,
  }) async => const [
    Accompagnement(
      id: 'c1',
      memberId: 'm1',
      type: 'couple',
      statut: 'en_cours',
    ),
  ];

  @override
  Future<List<RencontreAccompagnement>> getRencontresAccompagnement(
    String accompagnementId,
  ) async => const [
    RencontreAccompagnement(
      id: 'ren1',
      accompagnementId: 'c1',
      dateRencontre: '2026-12-01',
    ),
    RencontreAccompagnement(
      id: 'ren2',
      accompagnementId: 'c1',
      dateRencontre: '2026-12-08',
    ),
  ];

  @override
  Future<ProfilEglise> getPresentation(String code) async => ProfilEglise(
    eglise: code == _annexe.code ? _annexe : _mere,
    pasteurPrincipal: 'Pasteur Exemple',
    antennes: const [],
  );

  @override
  Future<EgliseParametres> getParametres() async => const EgliseParametres(
    adresse: 'Cocody Exemple',
    telephone: '0700000000',
    email: 'exemple@example.ci',
    devise: 'FCFA',
  );

  @override
  Future<List<DemandeLiaison>> getDemandesLiaison() async => const [];

  @override
  Future<FideleProfil> getMoi() async => const FideleProfil(
    user: AppUser(id: 'u1', fullName: 'Awa Exemple', email: 'awa@example.ci'),
    church: _mere,
    role: 'membre',
    memberId: 'm1',
    matricule: 'EX-001',
  );

  @override
  Future<List<RendezVous>> getRendezVousAdmin({String? statut}) async => const [
    RendezVous(
      id: 'rdv1',
      membreNom: 'Awa Exemple',
      dateSouhaitee: '2026-12-16',
      creneau: '10 h',
      motif: 'Avec le pasteur',
      statut: 'confirme',
    ),
    RendezVous(
      id: 'rdv2',
      membreNom: 'Koffi Exemple',
      dateSouhaitee: '2026-12-16',
      creneau: '14 h',
      motif: 'Avec le secrétariat',
      statut: 'en_attente',
    ),
    RendezVous(
      id: 'rdv3',
      membreNom: 'Couple Exemple',
      dateSouhaitee: '2026-12-16',
      creneau: '16 h',
      motif: 'Suivi de couple',
      statut: 'confirme',
    ),
  ];

  @override
  Future<List<CreneauPasteur>> getCreneauxPasteur() async => const [];

  @override
  Future<TransfertMembre?> getMonTransfert() async => transfert;

  @override
  Future<void> annulerMonTransfert(String id) async {
    transfert = null;
  }
}

class _EtatLot4 extends AppState {
  _EtatLot4(this._api, {required this.eglise, required this.roleTest});

  final ApiService _api;
  final Church eglise;
  final String roleTest;

  @override
  ApiService get api => _api;

  @override
  Church? get church => eglise;

  @override
  AppUser? get user => const AppUser(
    id: 'u1',
    fullName: 'Pasteur Exemple',
    email: 'pasteur@example.ci',
  );

  @override
  String? get role => roleTest;

  @override
  bool get isAdmin => roleTest == 'admin_eglise';

  @override
  bool get isMembre => roleTest == 'membre';

  @override
  bool get canManageFinances => isAdmin;

  @override
  bool get canReadFinances => isAdmin;

  @override
  String get roleLabel => isMembre ? 'Membre' : 'Admin d’église';

  @override
  Abonnement? get abonnement => Abonnement(
    estAnnexe: !eglise.isMere,
    statut: 'actif',
    plan: 'annuel',
    montantFcfa: 200000,
    dateExpiration: DateTime.now().add(const Duration(days: 42)),
    essaiJours: 30,
    lectureSeule: false,
  );
}

Future<void> _pomper(
  WidgetTester tester,
  Widget ecran, {
  Church eglise = _mere,
  String role = 'admin_eglise',
  _ApiLot4? api,
}) async {
  tester.view.physicalSize = const Size(390, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(
          value: _EtatLot4(api ?? _ApiLot4(), eglise: eglise, roleTest: role),
        ),
        ChangeNotifierProvider<PreferencesLocales>.value(
          value: PreferencesLocales(),
        ),
      ],
      child: MaterialApp(theme: AppTheme.theme, home: ecran),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets('Menu mère exacte, badges réels, aucun doublon', (tester) async {
    await _pomper(tester, const Scaffold(body: MaquetteMenu()));
    expect(find.text('Menu'), findsOneWidget);
    expect(find.text('Temple Exemple'), findsOneWidget);
    expect(find.textContaining('Tutelle ESC-0001'), findsOneWidget);
    expect(find.textContaining('Fidèle ESC-F-EXEMPLE'), findsOneWidget);
    expect(find.text('Pasteur Exemple'), findsOneWidget);
    expect(find.text('Pasteur Principal'), findsNothing);
    expect(find.text('Rechercher'), findsOneWidget);
    for (final titre in [
      'Gouvernance',
      'Conseil',
      'Mes annexes',
      'Passer sous tutelle',
      'Patrimoine',
      'Vie de l’église',
      'Prière',
      'Témoignages',
      'Calendrier',
      'Enseignements',
      'Compte',
      'Mon abonnement',
      'Assistant',
      'Paramètres',
    ]) {
      expect(find.text(titre), findsOneWidget, reason: titre);
    }
    expect(find.text('Nom ou code'), findsNothing);
    expect(find.text('En attente'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('42 j'), findsOneWidget);
    expect(find.text('Mon église mère'), findsNothing);
    expect(find.text('Abonnement'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Menu tutelle autonome, aucune porte hiérarchie', (tester) async {
    await _pomper(
      tester,
      const Scaffold(body: MaquetteMenu()),
      eglise: _annexe,
      api: _ApiSansDemande(),
    );
    expect(find.text('Mes annexes'), findsNothing);
    expect(find.text('Passer sous tutelle'), findsNothing);
    expect(find.text('Mon église mère'), findsNothing);
    expect(find.text('42 j'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Menu racine avec annexes sans Passer sous tutelle', (
    tester,
  ) async {
    const racineAvecAnnexes = Church(
      id: 'mere-exemple',
      code: 'ESC-0001',
      codeFidele: 'ESC-F-EXEMPLE',
      name: 'Ministère Exemple Complet',
      nomTemple: 'Temple Exemple',
      commune: 'Cocody',
      city: 'Cocody',
      paysIso: 'CI',
      country: 'Côte d’Ivoire',
      devise: 'FCFA',
      aDesAnnexes: true,
      status: 'active',
    );
    await _pomper(
      tester,
      const Scaffold(body: MaquetteMenu()),
      eglise: racineAvecAnnexes,
      api: _ApiSansDemande(),
    );
    expect(find.text('Mes annexes'), findsOneWidget);
    expect(find.text('Passer sous tutelle'), findsNothing);
    expect(find.text('Mon église mère'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Actes segments, couple, feuilles et nouvel acte', (
    tester,
  ) async {
    await _pomper(tester, const AttestationsScreen());
    expect(find.text('Actes'), findsOneWidget);
    expect(find.text('Actes et certificats'), findsNothing);
    expect(find.text('Retour'), findsOneWidget);
    expect(find.text('Ministère Exemple Complet'), findsOneWidget);
    expect(find.text('Temple Exemple · Cocody'), findsOneWidget);
    expect(find.text('Baptêmes'), findsNWidgets(2));
    expect(find.text('Awa Exemple'), findsOneWidget);
    expect(find.text('Attestations'), findsOneWidget);
    expect(find.text('Nouvel acte'), findsOneWidget);

    await tester.tap(find.text('Mariages').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Suivi de couple'), findsOneWidget);
    expect(find.text('Rencontre 2/6'), findsWidgets);

    await tester.tap(find.byTooltip('Actes'));
    await tester.pumpAndSettle();
    expect(find.text('Historique'), findsOneWidget);
    expect(find.text('Réglages Actes'), findsOneWidget);
    await tester.tap(find.text('Réglages Actes'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Année '), findsWidgets);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Imprimer'));
    await tester.pumpAndSettle();
    expect(find.text('Liste des mariages'), findsOneWidget);
    expect(find.text('Attestations'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Mon église fidèle exacte et transfert en attente', (
    tester,
  ) async {
    final api = _ApiLot4();
    await _pomper(tester, const MonEgliseScreen(), role: 'membre', api: api);
    expect(find.text('Mon église'), findsOneWidget);
    expect(find.text('Retour'), findsOneWidget);
    expect(find.text('Temple Exemple'), findsNWidgets(2));
    expect(find.text('Cocody'), findsWidgets);
    expect(find.text('ESC-0001'), findsNothing);
    for (final libelle in [
      'Nom complet',
      'Nom du temple',
      'Commune ou ville',
      'Pays',
      'Devise',
      'Demander un transfert',
    ]) {
      expect(find.text(libelle), findsOneWidget, reason: libelle);
    }
    expect(find.text('Matricule'), findsNothing);
    expect(find.text('Calendrier'), findsNothing);
    expect(
      find.text('Changement de localité, destination accepte'),
      findsNothing,
    );
    expect(find.textContaining('Côte d’Ivoire'), findsOneWidget);
    expect(find.text('Modifier le profil'), findsNothing);
    expect(find.text('Présentation'), findsNothing);
    expect(find.text('Identité'), findsNothing);

    api.transfert = const TransfertMembre(
      id: 'tr1',
      membreId: 'm1',
      membreNom: 'Awa Exemple',
      ancienMatricule: 'EX-001',
      egliseDepartId: 'mere-exemple',
      egliseDepartCode: 'ESC-0001',
      egliseDepartNom: 'Temple Exemple',
      egliseArriveeId: 'annexe-exemple',
      egliseArriveeCode: 'ESC-0002',
      egliseArriveeNom: 'Temple Annexe',
      motif: 'Déménagement Exemple',
      status: 'en_attente',
      decisionDepart: 'accepte',
      decisionArrivee: 'en_attente',
    );
    await _pomper(
      tester,
      MonEgliseScreen(key: UniqueKey()),
      role: 'membre',
      api: api,
    );
    expect(find.text('Demander un transfert'), findsNothing);
    expect(find.text('Destination'), findsOneWidget);
    expect(find.text('Temple Annexe'), findsOneWidget);
    expect(find.text('Rôle'), findsOneWidget);
    expect(find.text('Membre'), findsOneWidget);
    expect(find.text('Déménagement Exemple'), findsOneWidget);
    expect(find.text('Annuler la demande'), findsOneWidget);
    expect(find.text('Calendrier'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Mon église identité sans segments, codes QR et portes', (
    tester,
  ) async {
    await _pomper(tester, const MonEgliseIdentiteScreen());
    expect(find.text('Mon église'), findsOneWidget);
    expect(find.text('Présentation'), findsNothing);
    expect(find.text('Identité'), findsNothing);
    expect(find.text('Informations'), findsOneWidget);
    expect(find.text('Codes et QR'), findsOneWidget);
    expect(find.text('ESC-0001'), findsOneWidget);
    expect(find.text('ESC-F-EXEMPLE'), findsOneWidget);
    expect(find.text('Invitations'), findsNothing);
    expect(find.text('Rôles'), findsNothing);
    expect(find.text('Rôles et responsables'), findsNothing);
    for (final titre in ['Horaires', 'Contacts', 'Identité institutionnelle']) {
      expect(find.text(titre), findsOneWidget, reason: titre);
    }
    expect(find.byTooltip('Codes et QR'), findsOneWidget);
    await tester.tap(find.byTooltip('Plus d’actions').first);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Invitations'), findsOneWidget);
    expect(find.text('Rôles et responsables'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Captures lot 4, cinq écrans 390', (tester) async {
    await _pomper(tester, const MemberFormScreen());
    await expectLater(
      find.byType(MemberFormScreen),
      matchesGoldenFile('goldens/lot4_nouveau_membre_390.png'),
    );
    await _pomper(tester, const RendezVousAdminScreen());
    await expectLater(
      find.byType(RendezVousAdminScreen),
      matchesGoldenFile('goldens/lot4_rendez_vous_390.png'),
    );
    await _pomper(tester, const AttestationsScreen());
    await expectLater(
      find.byType(AttestationsScreen),
      matchesGoldenFile('goldens/lot4_actes_390.png'),
    );
    await _pomper(tester, const Scaffold(body: MaquetteMenu()));
    await expectLater(
      find.byType(MaquetteMenu),
      matchesGoldenFile('goldens/lot4_menu_390.png'),
    );
    await _pomper(tester, const MonEgliseScreen(), role: 'membre');
    await expectLater(
      find.byType(MonEgliseScreen),
      matchesGoldenFile('goldens/lot4_mon_eglise_390.png'),
    );
    const membreExemple = Member(
      id: 'm1',
      matricule: 'EX-001',
      fullName: 'Awa Exemple Long Nom Entier',
      phone: '0700000000',
      email: 'awa.exemple.long.courriel@example.ci',
      birthDate: '1990-01-01',
      fonction: 'Pasteur Principal',
      status: 'actif',
    );
    await _pomper(tester, const MemberDetailScreen(member: membreExemple));
    expect(find.text('Code QR'), findsOneWidget);
    expect(find.text('Modifier'), findsOneWidget);
    await expectLater(
      find.byType(MemberDetailScreen),
      matchesGoldenFile('goldens/correction_fiche_membre_390.png'),
    );
    await _pomper(tester, const MemberFormScreen(member: membreExemple));
    expect(find.text('EX-001'), findsOneWidget);
    expect(find.text('Courriel'), findsOneWidget);
    await expectLater(
      find.byType(MemberFormScreen),
      matchesGoldenFile('goldens/correction_modifier_membre_390.png'),
    );
    await _pomper(tester, const PastoralScreen());
    expect(find.text('Visite'), findsWidgets);
    await expectLater(
      find.byType(PastoralScreen),
      matchesGoldenFile('goldens/correction_radar_390.png'),
    );
    await _pomper(tester, const PublierScreen());
    expect(find.text('Publier'), findsWidgets);
    expect(find.text('Culte'), findsOneWidget);
    expect(find.text('Activité'), findsOneWidget);
    expect(find.text('Annonce'), findsOneWidget);
    expect(find.text('Changer'), findsOneWidget);
    expect(find.text('Titre'), findsOneWidget);
    expect(find.text('Date'), findsOneWidget);
    expect(find.text('Heure de début'), findsOneWidget);
    expect(find.text('09:00'), findsOneWidget);
    expect(find.text('11:00'), findsOneWidget);
    expect(find.textContaining('Publication immédiate'), findsNothing);
    expect(find.text('Destinataires'), findsNothing);
    await expectLater(
      find.byType(PublierScreen),
      matchesGoldenFile('goldens/correction_publier_390.png'),
    );
    await _pomper(tester, const IdentiteInstitutionnelleScreen());
    expect(find.text('Enregistrer'), findsOneWidget);
    await expectLater(
      find.byType(IdentiteInstitutionnelleScreen),
      matchesGoldenFile('goldens/correction_identite_390.png'),
    );
    await _pomper(
      tester,
      Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: MaquettePilule(
            onglets: const [
              MaquetteOnglet(icone: 'home', libelle: 'Accueil'),
              MaquetteOnglet(icone: 'users', libelle: 'Membres'),
              MaquetteOnglet(
                icone: 'calendar-pilule',
                libelle: 'Cultes',
                badge: 120,
              ),
              MaquetteOnglet(icone: 'wallet', libelle: 'Finances'),
              MaquetteOnglet(icone: 'book-open', libelle: 'Bible'),
            ],
            indexActif: 2,
            onTap: (_) {},
            avatarNom: 'Pasteur Exemple',
          ),
        ),
      ),
    );
    expect(find.text('99+'), findsOneWidget);
    await expectLater(
      find.byType(MaquettePilule),
      matchesGoldenFile('goldens/correction_pilule_cultes_390.png'),
    );
    await _pomper(tester, const FinancesScreen(sectionInitiale: 2));
    expect(find.text('Budget'), findsNothing);
    expect(find.text('Suivi par poste'), findsNothing);
    expect(find.text('Exports'), findsNothing);
    // Fond blanc pur, golden binaire non poussable connecteur.
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
      const Color(0xFFFFFFFF),
    );
    await tester.tap(find.text('Rapports').first);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('États financiers'), findsNothing);
    expect(find.text('Bilan'), findsNothing);
    expect(find.byTooltip('Envoyer par mail'), findsOneWidget);
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor,
      const Color(0xFFFFFFFF),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });
}
