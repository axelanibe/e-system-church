import 'package:esystem_church/config/app_theme.dart';
import 'package:esystem_church/models/church.dart';
import 'package:esystem_church/screens/personnel_complements_screen.dart';
import 'package:esystem_church/services/api_service.dart';
import 'package:esystem_church/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'faux_api_service.dart';

class _ApiComplements extends FauxApiService {
  String statutConge = 'demande';
  bool archive = false;
  bool accesActif = true;
  bool regleActive = true;

  @override
  Future<Map<String, dynamic>> accesPersonnel() async => {
    'mon_niveau': 'gestion',
    'peut_gerer_acces': true,
    'acces': [
      {
        'id': 'acces-1',
        'utilisateur_nom': 'Secrétaire Exemple',
        'utilisateur_role': 'membre',
        'niveau': 'lecture',
        'statut': accesActif ? 'actif' : 'revoque',
        'created_at': '2026-12-01T10:00:00Z',
        'attribue_par_nom': 'Admin Exemple',
        'revoque_le': accesActif ? null : '2026-12-19T10:00:00Z',
      },
    ],
    'candidats': [
      {
        'user_id': 'u-secretaire',
        'role': 'membre',
        'full_name': 'Secrétaire Exemple',
        'email': 'secretaire@test.local',
      },
    ],
  };

  @override
  Future<Map<String, dynamic>> revoquerAccesPersonnel(String accesId) async {
    accesActif = false;
    return {'id': accesId, 'statut': 'revoque'};
  }

  @override
  Future<List<Map<String, dynamic>>> listePersonnel({
    String? q,
    String? statut,
  }) async => [
    {'id': 'pers-1', 'nom': 'Pasteur Exemple', 'actif': true},
  ];

  @override
  Future<List<Map<String, dynamic>>> listeCongesPersonnel({
    String? annee,
  }) async => [
    {
      'id': 'conge-1',
      'personnel_nom': 'Pasteur Exemple',
      'libelle': 'Congé annuel',
      'date_debut': '2026-08-03',
      'date_fin': '2026-08-07',
      'jours': 5,
      'statut': statutConge,
    },
  ];

  @override
  Future<Map<String, dynamic>> statutCongePersonnel(
    String congeId,
    String statut,
  ) async {
    statutConge = statut;
    return {'id': congeId, 'statut': statut};
  }

  @override
  Future<List<Map<String, dynamic>>> listeDocumentsPersonnel({
    bool? archives,
  }) async =>
      archive == (archives ?? false)
          ? [
            {
              'id': 'doc-1',
              'titre': 'Contrat signé',
              'personnel_nom': 'Pasteur Exemple',
              'categorie': 'Contrat',
              'reference': 'DOC-001',
              'archive': archive,
            },
          ]
          : [];

  @override
  Future<Map<String, dynamic>> archivageDocumentPersonnel(
    String documentId,
    bool archive,
  ) async {
    this.archive = archive;
    return {'id': documentId, 'archive': archive};
  }

  @override
  Future<List<Map<String, dynamic>>> listeReglesPaysPersonnel() async => [
    {
      'id': 'regle-1',
      'pays': 'Côte d’Ivoire',
      'titre': 'Règle interne déclarée',
      'description': 'Texte déclaré par l’église.',
      'actif': regleActive,
    },
  ];

  @override
  Future<Map<String, dynamic>> corrigerReglePaysPersonnel(
    String regleId,
    Map<String, dynamic> champs,
  ) async {
    regleActive = champs['actif'] == true;
    return {'id': regleId, 'actif': regleActive};
  }

  @override
  Future<Map<String, dynamic>> rapportAnnuelPersonnel({String? annee}) async =>
      {
        'annee': 2026,
        'effectif_actif': 1,
        'employes': 1,
        'prestataires': 0,
        'benevoles': 0,
        'paies_payees': 1,
        'masse_brute_payee_fcfa': 300000,
        'total_avantages_payes_fcfa': 50000,
        'total_retenues_payees_fcfa': 20000,
        'masse_nette_payee_fcfa': 330000,
        'reste_valide_a_payer_fcfa': 0,
        'declarations_deposees': 0,
        'conges_approuves': 1,
        'jours_conges_approuves': 5,
        'documents_actifs': 0,
        'documents_archives': 1,
        'mois': [
          {
            'periode': '2026-12',
            'paies_payees': 1,
            'masse_nette_payee_fcfa': 330000,
          },
        ],
      };
}

class _Etat extends AppState {
  _Etat(this._api);
  final ApiService _api;

  @override
  ApiService get api => _api;

  @override
  Church? get church => const Church(
    id: 'eglise-test',
    code: 'ESC-0001',
    name: 'Église Test',
    status: 'active',
  );

  @override
  bool get isAdmin => true;
}

Future<void> _pomper(
  WidgetTester tester,
  _ApiComplements api, {
  Size taille = const Size(390, 844),
  Widget? ecran,
}) async {
  tester.view.physicalSize = taille;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: _Etat(api),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.theme,
        home: ecran ?? const PersonnelComplementsScreen(),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  testWidgets('entrée unique ouvre les compléments 390', (tester) async {
    await _pomper(
      tester,
      _ApiComplements(),
      ecran: const Scaffold(body: PersonnelComplementsEntree()),
    );
    await tester.tap(find.text('Accès, congés, documents, rapport'));
    await tester.pumpAndSettle();
    expect(find.text('Personnel, compléments'), findsOneWidget);
    expect(find.text('Niveau : Gestion'), findsOneWidget);
    expect(find.textContaining('Accès ·'), findsOneWidget);
    expect(find.textContaining('Lecture voit'), findsNothing);
    await expectLater(
      find.byType(PersonnelComplementsScreen),
      matchesGoldenFile('goldens/personnel_complements_390.png'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('accès nommé révocation et historique', (tester) async {
    final api = _ApiComplements();
    await _pomper(tester, api);
    expect(find.text('Secrétaire Exemple'), findsOneWidget);
    expect(find.textContaining('Lecture · Actif'), findsOneWidget);
    await tester.tap(find.text('Révoquer'));
    await tester.pumpAndSettle();
    expect(api.accesActif, isFalse);
    expect(find.textContaining('Lecture · Révoqué'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('congé approuvé, document archivé, règle désactivée', (
    tester,
  ) async {
    final api = _ApiComplements();
    await _pomper(tester, api);
    await tester.tap(find.textContaining('Congés ·'));
    await tester.pumpAndSettle();
    expect(find.textContaining('5 jours · En demande'), findsOneWidget);
    await tester.tap(find.text('Approuver'));
    await tester.pumpAndSettle();
    expect(api.statutConge, 'approuve');

    await tester.tap(find.textContaining('Documents ·'));
    await tester.pumpAndSettle();
    expect(find.text('Contrat signé'), findsOneWidget);
    await tester.tap(find.text('Archiver'));
    await tester.pumpAndSettle();
    expect(api.archive, isTrue);
    expect(find.text('Aucun document actif.'), findsOneWidget);

    await tester.ensureVisible(find.textContaining('Règles pays ·'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Règles pays ·'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Règle interne déclarée'), findsOneWidget);
    await tester.tap(find.text('Désactiver'));
    await tester.pumpAndSettle();
    expect(api.regleActive, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rapport annuel totaux et mois logiciel 1440', (tester) async {
    await _pomper(tester, _ApiComplements(), taille: const Size(1440, 900));
    await tester.tap(find.text('Rapport'));
    await tester.pumpAndSettle();
    expect(find.text('Rapport annuel'), findsOneWidget);
    expect(find.textContaining('330 000 FCFA'), findsWidgets);
    expect(find.text('PDF'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.text('2026-12'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
